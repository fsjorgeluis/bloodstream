import AppKit
import Darwin
import Foundation

final class E2ELoginItemService: LoginItemServicing {
    private(set) var state: LoginItemState = .disabled

    func setEnabled(_ enabled: Bool) throws {
        state = enabled ? .enabled : .disabled
    }

    func openLoginItems() {}
}

/// Controller/model-driven UI E2E driver, compiled into the app but inert unless launched with
/// `--e2e <scenario>`. It never uses Accessibility APIs and runs scenario steps on the main actor.
@MainActor
final class UIE2EDriver {
    struct Step: Codable {
        let name: String
        let passed: Bool
        let detail: String
    }

    struct Report: Codable {
        let scenario: String
        let steps: [Step]
        let passed: Bool
        let finishedAt: String
        let limitations: String
        let screenshots: [String]
    }

    private struct SavedPasteboardItem {
        let entries: [(NSPasteboard.PasteboardType, Data)]
    }

    static let limitations = "Controller/model-driven UI verification using real app objects and the real engine; it does not simulate physical pointer/keyboard input or require Accessibility TCC. Requires a logged-in macOS GUI session; screenshots are best-effort evidence, not assertions."

    private let panel: PanelController
    private let engineClient: EngineClient
    private let scenario: String
    private let defaults: UserDefaults
    private let outDir: URL
    private let openSettings: () -> Void
    private let settingsIsKeyWindow: () -> Bool
    private let updateSettings: (LauncherPreferences) -> Bool
    private let setLoginItemEnabled: (Bool) -> Bool
    private let loginItemEnabled: () -> Bool

    private var steps: [Step] = []
    private var screenshots: [String] = []
    private var started = false
    private var finished = false
    private var engineReady = false
    private var lastEngineFailure: String?

    private enum ClipboardRestoreOutcome: Equatable {
        case restored
        case skippedNewerCopy
        case failed
    }

    private struct ClipboardBackup {
        let changeCount: Int
        let nonce: String
    }

    init(
        panel: PanelController,
        engineClient: EngineClient,
        scenario: String,
        defaults: UserDefaults,
        outDir: URL,
        openSettings: @escaping () -> Void,
        settingsIsKeyWindow: @escaping () -> Bool,
        updateSettings: @escaping (LauncherPreferences) -> Bool,
        setLoginItemEnabled: @escaping (Bool) -> Bool,
        loginItemEnabled: @escaping () -> Bool
    ) {
        self.panel = panel
        self.engineClient = engineClient
        self.scenario = scenario
        self.defaults = defaults
        self.outDir = outDir
        self.openSettings = openSettings
        self.settingsIsKeyWindow = settingsIsKeyWindow
        self.updateSettings = updateSettings
        self.setLoginItemEnabled = setLoginItemEnabled
        self.loginItemEnabled = loginItemEnabled
    }

    func begin() {
        guard !started else { return }
        started = true
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        Task { @MainActor in
            await self.run()
        }
    }

    func engineBecameReady() {
        engineReady = true
    }

    func engineFailed(_ error: EngineError) {
        lastEngineFailure = error.displayMessage
    }

    private func run() async {
        if scenario == "ui-settings" {
            await runSettings()
            await finish()
            return
        }
        let ready = await waitUntil(timeout: 12) { self.engineReady }
        await record(
            "engine ready",
            passed: ready,
            detail: ready ? "engine handshake completed" : (lastEngineFailure ?? "engine not ready within 12 s")
        )
        guard ready else {
            await finish()
            return
        }
        if scenario == "ui-panel" {
            await runPanel()
        } else {
            await record("known E2E scenario", passed: false, detail: "unknown scenario \(scenario)")
        }
        await finish()
    }

    private func runSettings() async {
        openSettings()
        let opened = await waitUntil(timeout: 2) { self.settingsIsKeyWindow() }
        await record("Settings opens without waiting for the engine", passed: opened,
                     detail: opened ? "the reusable Settings window became key before engine readiness" : "Settings did not become key")
        guard opened else { return }

        let root = LauncherPreferencesStore.defaultDataDirectory()
        var changed = LauncherPreferences.defaults
        changed.appearance = .dark
        changed.accent = .neutral
        changed.transparency = .solid
        let applied = updateSettings(changed)
        await record("appearance preferences save from an isolated data directory", passed: applied,
                     detail: applied ? root.path : "settings update rejected")
        await record("panel receives appearance and solid-surface preferences live", passed: panel.e2eThemeMatches(changed),
                     detail: panel.e2eThemeMatches(changed) ? "theme tokens match saved values" : "theme tokens did not update")
        let reloaded = LauncherPreferencesStore(dataDirectory: root).load()
        await record("appearance preferences survive a settings reload", passed: reloaded == changed,
                     detail: reloaded == changed ? "reloaded from the isolated preferences file" : "reloaded values differed")
        _ = updateSettings(.defaults)
        let enabled = setLoginItemEnabled(true) && loginItemEnabled()
        let disabled = setLoginItemEnabled(false) && !loginItemEnabled()
        await record("login status follows the injected fake service", passed: enabled && disabled,
                     detail: enabled && disabled ? "enable and disable states reflected" : "fake status did not follow requests")
    }

    // MARK: - ui-panel scenario

    private func runPanel() async {
        panel.e2eSetSuppressResignKeyHide(true)
        guard defaults !== UserDefaults.standard else {
            await record("isolated defaults suite is used", passed: false, detail: "refusing to write to standard defaults in E2E mode")
            return
        }
        let markerKey = "e2e.defaults.marker"
        let markerValue = "run-\(UUID().uuidString)"
        defaults.set(markerValue, forKey: markerKey)
        let suiteRead = defaults.string(forKey: markerKey) == markerValue
        let standardValue = UserDefaults.standard.string(forKey: markerKey)
        await record(
            "isolated defaults suite is used",
            passed: suiteRead && standardValue == nil,
            detail: suiteRead && standardValue == nil
                ? "isolated suite read back marker; standard domain untouched"
                : "suiteRead=\(suiteRead) standardLeak=\(standardValue != nil)"
        )

        panel.handleHotkey(timestamp: DispatchTime.now().uptimeNanoseconds)
        let shown = await waitUntil(timeout: 4) { self.panel.e2eIsPanelVisible() }
        await record(
            "panel shows via hotkey handler",
            passed: shown && panel.e2ePanelWindowNumber() > 0,
            detail: shown ? "window \(panel.e2ePanelWindowNumber()) visible" : "panel did not become visible"
        )

        let fixturePath = expectedFixturePath()
        let fixtureGeneration = panel.e2eSetSearchText("fixture")
        let fixtureReady = await waitUntil(timeout: 6) {
            self.panel.e2eAcceptedGeneration() == fixtureGeneration
                && self.panel.e2eResults().contains { self.isExpectedFixture($0, expectedPath: fixturePath) }
        }
        await record(
            "fixture query renders app result",
            passed: fixtureReady,
            detail: fixtureReady ? resultSummary() : "expected Fixture.app result missing (\(resultSummary()))"
        )
        if fixtureReady {
            await captureScreenshot(named: "01-panel-fixture-results")
        }

        var navQuery = ""
        for candidate in ["t", "a", "e"] {
            let generation = panel.e2eSetSearchText(candidate)
            let ready = await waitUntil(timeout: 6) {
                self.panel.e2eAcceptedGeneration() == generation && self.panel.e2eResults().count >= 2
            }
            if ready {
                navQuery = candidate
                break
            }
        }
        if !navQuery.isEmpty {
            panel.e2eMoveSelection(by: 1)
            let movedDown = panel.e2eSelectedRow() == 1
            panel.e2eMoveSelection(by: -1)
            let movedUp = panel.e2eSelectedRow() == 0
            panel.e2eMoveSelection(by: -1)
            let clamped = panel.e2eSelectedRow() == 0
            await record(
                "arrow navigation moves selection within bounds",
                passed: movedDown && movedUp && clamped,
                detail: "query=\(navQuery) down=\(movedDown) up=\(movedUp) clamp=\(clamped)"
            )
        } else {
            await record("arrow navigation moves selection within bounds", passed: false, detail: "no query produced two results")
        }

        let calcGeneration = panel.e2eSetSearchText("2+2")
        let calcReady = await waitUntil(timeout: 6) {
            guard self.panel.e2eAcceptedGeneration() == calcGeneration,
                  let first = self.panel.e2eResults().first else { return false }
            return first.kind == "calculator"
                && first.status == "ok"
                && first.title == "4"
                && first.copyValue == "4"
                && first.subtitle == "2+2"
                && self.panel.e2eSelectedRow() == 0
        }
        await record(
            "calculator result row renders canonical value",
            passed: calcReady && panel.e2eFlowBarState() == .calculatorResult,
            detail: "\(resultSummary()) flowBar=\(panel.e2eFlowBarState())"
        )
        if calcReady {
            await captureScreenshot(named: "02-calculator-result")
            if let backup = await prepareClipboardBackup() {
                let pasteboard = NSPasteboard.general
                let snapshot = currentPasteboardSnapshot()
                let beforeCount = pasteboard.changeCount
                if beforeCount != backup.changeCount {
                    await record("calculator Enter copies canonical 4 and keeps panel visible", passed: false, detail: "clipboard changed before test write; activation skipped")
                } else {
                    panel.e2eActivateSelected()
                    // Capture ownership from the synchronous test write before waiting/recording.
                    let ownedChangeCount = pasteboard.changeCount
                    let wroteClipboard = ownedChangeCount != beforeCount
                    if wroteClipboard {
                        writeClipboardArm(changeCount: ownedChangeCount, backupChangeCount: backup.changeCount)
                    }
                    let copied = wroteClipboard && pasteboard.string(forType: .string) == "4"
                    let visibleAfterCopy = panel.e2eIsPanelVisible()
                    await record(
                        "calculator Enter copies canonical 4 and keeps panel visible",
                        passed: copied && visibleAfterCopy,
                        detail: "copied=\(copied) visible=\(visibleAfterCopy)"
                    )
                    if wroteClipboard {
                        let outcome = restorePasteboardIfOwned(snapshot, expectedChangeCount: ownedChangeCount)
                        clearClipboardArm()
                        await record(
                            "clipboard restored to pre-run value",
                            passed: outcome != .failed,
                            detail: "restored=\(outcome == .restored) newerCopyPreserved=\(outcome == .skippedNewerCopy)"
                        )
                    } else {
                        await record("clipboard restored to pre-run value", passed: true, detail: "unchanged=true")
                    }
                }
            } else {
                await record("calculator Enter copies canonical 4 and keeps panel visible", passed: false, detail: "clipboard backup handshake failed; activation skipped")
            }
        } else {
            await record("calculator Enter copies canonical 4 and keeps panel visible", passed: false, detail: "calculator result not ready")
        }

        let errorGeneration = panel.e2eSetSearchText("1/0")
        let errorReady = await waitUntil(timeout: 6) {
            guard self.panel.e2eAcceptedGeneration() == errorGeneration,
                  let first = self.panel.e2eResults().first else { return false }
            return first.kind == "calculator"
                && first.status == "error"
                && first.id == "calc:error:1/0"
                && first.copyValue == nil
                && self.panel.e2eSelectedRow() == 0
        }
        if errorReady {
            let clipboardChangeCountBeforeError = NSPasteboard.general.changeCount
            panel.e2eActivateSelected()
            try? await Task.sleep(for: .milliseconds(250))
            let clipboardChangeCountAfterError = NSPasteboard.general.changeCount
            let clipboardUnchanged = clipboardChangeCountAfterError == clipboardChangeCountBeforeError
            await record(
                "calculator error row renders and Enter is a no-op",
                passed: panel.e2eFlowBarState() == .calculatorError
                    && clipboardUnchanged
                    && panel.e2eIsPanelVisible(),
                detail: "\(resultSummary()) flowBar=\(panel.e2eFlowBarState()) clipboardUnchanged=\(clipboardUnchanged)"
            )
            await captureScreenshot(named: "03-calculator-error")
        } else {
            await record(
                "calculator error row renders and Enter is a no-op",
                passed: false,
                detail: "error row not ready; activation skipped (\(resultSummary()))"
            )
        }

        let openGeneration = panel.e2eSetSearchText("fixture")
        let openReady = await waitUntil(timeout: 6) {
            guard self.panel.e2eAcceptedGeneration() == openGeneration,
                  let first = self.panel.e2eResults().first else { return false }
            return self.isExpectedFixture(first, expectedPath: fixturePath) && self.panel.e2eSelectedRow() == 0
        }
        if openReady {
            panel.e2eActivateSelected()
            let markerPath = ProcessInfo.processInfo.environment["BLOODSTREAM_E2E_FIXTURE_MARKER"] ?? ""
            let markerSeen = await waitUntil(timeout: 8) {
                guard !markerPath.isEmpty,
                      let contents = try? String(contentsOfFile: markerPath, encoding: .utf8) else { return false }
                return contents.contains("launched")
            }
            let hidden = await waitUntil(timeout: 4) { !self.panel.e2eIsPanelVisible() }
            await record(
                "Enter opens fixture app via NSWorkspace and hides panel",
                passed: markerSeen && hidden,
                detail: "marker=\(markerSeen) hidden=\(hidden)"
            )
        } else {
            await record("Enter opens fixture app via NSWorkspace and hides panel", passed: false, detail: "fixture result not ready")
        }

        panel.handleHotkey(timestamp: DispatchTime.now().uptimeNanoseconds)
        let shownAgain = await waitUntil(timeout: 4) { self.panel.e2eIsPanelVisible() }
        panel.e2eCancel()
        let hiddenByEscape = await waitUntil(timeout: 4) { !self.panel.e2eIsPanelVisible() }
        await record(
            "Escape hides panel",
            passed: shownAgain && hiddenByEscape,
            detail: "shown=\(shownAgain) hidden=\(hiddenByEscape)"
        )
    }

    // MARK: - Helpers

    private func resultSummary() -> String {
        guard let first = panel.e2eResults().first else { return "no results" }
        return "first=\(first.kind):\(first.title) copyValue=\(first.copyValue ?? "nil") count=\(panel.e2eResults().count)"
    }

    private func record(_ name: String, passed: Bool, detail: String) async {
        steps.append(Step(name: name, passed: passed, detail: detail))
        let line = passed ? "PASS  \(name)" : "FAIL  \(name) — \(detail)"
        print(line)
        fflush(stdout)
        writeReport(final: false)
    }

    private func waitUntil(timeout: Double, interval: Double = 0.08, _ condition: @escaping () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(Int(interval * 1000)))
        }
        return condition()
    }

    private func captureScreenshot(named name: String) async {
        let windowNumber = panel.e2ePanelWindowNumber()
        guard panel.e2eIsPanelVisible(), windowNumber > 0 else {
            print("NOTE screenshot \(name) skipped: panel not visible")
            fflush(stdout)
            return
        }
        let path = outDir.appendingPathComponent("\(name).png").path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-l", String(windowNumber), path]
        var captured = false
        var captureMethod = "screencapture"
        do {
            try process.run()
            process.waitUntilExit()
            let data = (try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data()
            captured = process.terminationStatus == 0 && data.count > 0
        } catch {
            captured = false
        }
        if !captured {
            // No Screen Recording permission: capture the panel's own rendered view instead.
            captured = panel.e2eSnapshotPNG(to: path)
            captureMethod = "view-snapshot"
        }
        let data = (try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data()
        if captured, data.count > 0 {
            screenshots.append("\(name).png")
            print("NOTE screenshot \(name).png (\(captureMethod))")
            fflush(stdout)
        } else {
            print("NOTE screenshot \(name) skipped (screencapture unavailable and view snapshot produced no image)")
            fflush(stdout)
        }
    }

    private func expectedFixturePath() -> String {
        guard let raw = ProcessInfo.processInfo.environment[E2EIsolation.fixtureAppKey], !raw.isEmpty else { return "" }
        return canonicalPath(raw)
    }

    private func canonicalPath(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else {
            return URL(fileURLWithPath: path).standardizedFileURL.path
        }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private func isExpectedFixture(_ item: AppResult, expectedPath: String) -> Bool {
        guard !expectedPath.isEmpty else { return false }
        return item.kind == "app"
            && item.title == "Fixture"
            && item.path == expectedPath
            && item.id == "app:\(expectedPath)"
    }

    private func currentPasteboardSnapshot() -> [SavedPasteboardItem] {
        let pasteboard = NSPasteboard.general
        var saved: [SavedPasteboardItem] = []
        for item in pasteboard.pasteboardItems ?? [] {
            var entries: [(NSPasteboard.PasteboardType, Data)] = []
            for type in item.types {
                if let data = item.data(forType: type) {
                    entries.append((type, data))
                }
            }
            entries.sort { $0.0.rawValue < $1.0.rawValue }
            saved.append(SavedPasteboardItem(entries: entries))
        }
        return saved
    }

    private func pasteboardSnapshotMatches(_ lhs: [SavedPasteboardItem], _ rhs: [SavedPasteboardItem]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        for (left, right) in zip(lhs, rhs) {
            guard left.entries.count == right.entries.count else { return false }
            for ((leftType, leftData), (rightType, rightData)) in zip(left.entries, right.entries) {
                guard leftType == rightType, leftData == rightData else { return false }
            }
        }
        return true
    }

    private func prepareClipboardBackup() async -> ClipboardBackup? {
        let readyURL = outDir.appendingPathComponent("clipboard-ready.json")
        let ackURL = outDir.appendingPathComponent("clipboard-ack.json")
        for _ in 0..<8 {
            let preWriteCount = NSPasteboard.general.changeCount
            let nonce = UUID().uuidString
            let readyPayload: [String: Any] = ["nonce": nonce, "preWriteChangeCount": preWriteCount]
            guard let readyData = try? JSONSerialization.data(withJSONObject: readyPayload, options: [.sortedKeys]) else {
                return nil
            }
            do {
                try readyData.write(to: readyURL, options: .atomic)
            } catch {
                return nil
            }
            var ackedCount: Int?
            let gotAck = await waitUntil(timeout: 1.0, interval: 0.03) {
                guard let data = try? Data(contentsOf: ackURL),
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let ackNonce = object["nonce"] as? String,
                      ackNonce == nonce,
                      let count = object["changeCount"] as? Int else {
                    return false
                }
                ackedCount = count
                return true
            }
            if gotAck, let ack = ackedCount, ack == preWriteCount, ack == NSPasteboard.general.changeCount {
                return ClipboardBackup(changeCount: ack, nonce: nonce)
            }
            try? await Task.sleep(for: .milliseconds(40))
        }
        return nil
    }

    private func writeClipboardArm(changeCount: Int, backupChangeCount: Int) {
        let url = outDir.appendingPathComponent("clipboard-arm.json")
        let payload: [String: Any] = ["changeCount": changeCount, "backupChangeCount": backupChangeCount]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func clearClipboardArm() {
        try? FileManager.default.removeItem(at: outDir.appendingPathComponent("clipboard-arm.json"))
    }

    private func restorePasteboardIfOwned(
        _ snapshot: [SavedPasteboardItem],
        expectedChangeCount: Int
    ) -> ClipboardRestoreOutcome {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount == expectedChangeCount else {
            return .skippedNewerCopy
        }
        pasteboard.clearContents()
        let items: [NSPasteboardItem] = snapshot.map { savedItem in
            let item = NSPasteboardItem()
            for (type, data) in savedItem.entries {
                item.setData(data, forType: type)
            }
            return item
        }
        if !items.isEmpty {
            pasteboard.writeObjects(items)
        }
        return pasteboardSnapshotMatches(snapshot, currentPasteboardSnapshot()) ? .restored : .failed
    }

    private func writeReport(final: Bool) {
        let report = Report(
            scenario: scenario,
            steps: steps,
            passed: steps.allSatisfy(\.passed),
            finishedAt: ISO8601DateFormatter().string(from: Date()),
            limitations: Self.limitations,
            screenshots: screenshots
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(report) else { return }
        try? data.write(to: outDir.appendingPathComponent("report.json"), options: .atomic)
        if final {
            try? data.write(to: outDir.appendingPathComponent("e2e-done.json"), options: .atomic)
        }
    }

    private func finish() async {
        guard !finished else { return }
        finished = true
        writeReport(final: true)
        print("E2E UI driver finished scenario=\(scenario) passed=\(steps.allSatisfy(\.passed))")
        fflush(stdout)
        try? await Task.sleep(for: .milliseconds(150))
        NSApp.terminate(nil)
    }
}
