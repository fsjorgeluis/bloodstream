import AppKit
import Darwin
import Foundation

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

    private var steps: [Step] = []
    private var screenshots: [String] = []
    private var started = false
    private var finished = false
    private var engineReady = false
    private var lastEngineFailure: String?
    private var savedPasteboard: [SavedPasteboardItem]?
    private var savedClipboardText: String?

    init(panel: PanelController, engineClient: EngineClient, scenario: String, defaults: UserDefaults, outDir: URL) {
        self.panel = panel
        self.engineClient = engineClient
        self.scenario = scenario
        self.defaults = defaults
        self.outDir = outDir
    }

    func begin() {
        guard !started else { return }
        started = true
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        snapshotPasteboard()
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

    // MARK: - ui-panel scenario

    private func runPanel() async {
        panel.e2eSetSuppressResignKeyHide(true)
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

        let fixtureGeneration = panel.e2eSetSearchText("fixture")
        let fixtureReady = await waitUntil(timeout: 6) {
            self.panel.e2eAcceptedGeneration() == fixtureGeneration
                && self.panel.e2eResults().contains { $0.kind == "app" && $0.title == "Fixture" && $0.path.hasSuffix("/Fixture.app") }
        }
        await record(
            "fixture query renders app result",
            passed: fixtureReady,
            detail: fixtureReady ? resultSummary() : "Fixture.app result missing (\(resultSummary()))"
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
            panel.e2eActivateSelected()
            let copied = await waitUntil(timeout: 2) {
                NSPasteboard.general.string(forType: .string) == "4"
            }
            await record(
                "calculator Enter copies canonical 4 and keeps panel visible",
                passed: copied && panel.e2eIsPanelVisible(),
                detail: "clipboard=\(NSPasteboard.general.string(forType: .string) ?? "nil") visible=\(panel.e2eIsPanelVisible())"
            )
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
        let clipboardBeforeError = NSPasteboard.general.string(forType: .string)
        panel.e2eActivateSelected()
        try? await Task.sleep(for: .milliseconds(250))
        let clipboardAfterError = NSPasteboard.general.string(forType: .string)
        await record(
            "calculator error row renders and Enter is a no-op",
            passed: errorReady
                && panel.e2eFlowBarState() == .calculatorError
                && clipboardAfterError == clipboardBeforeError
                && panel.e2eIsPanelVisible(),
            detail: "\(resultSummary()) flowBar=\(panel.e2eFlowBarState()) clipboardUnchanged=\(clipboardAfterError == clipboardBeforeError)"
        )
        if errorReady {
            await captureScreenshot(named: "03-calculator-error")
        }

        let openGeneration = panel.e2eSetSearchText("fixture")
        let openReady = await waitUntil(timeout: 6) {
            guard self.panel.e2eAcceptedGeneration() == openGeneration,
                  let first = self.panel.e2eResults().first else { return false }
            return first.kind == "app" && first.title == "Fixture" && self.panel.e2eSelectedRow() == 0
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

    private func snapshotPasteboard() {
        let pasteboard = NSPasteboard.general
        savedClipboardText = pasteboard.string(forType: .string)
        var saved: [SavedPasteboardItem] = []
        for item in pasteboard.pasteboardItems ?? [] {
            var entries: [(NSPasteboard.PasteboardType, Data)] = []
            for type in item.types {
                if let data = item.data(forType: type) {
                    entries.append((type, data))
                }
            }
            saved.append(SavedPasteboardItem(entries: entries))
        }
        savedPasteboard = saved
    }

    private func restorePasteboard() {
        guard let saved = savedPasteboard else { return }
        savedPasteboard = nil
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let items: [NSPasteboardItem] = saved.map { savedItem in
            let item = NSPasteboardItem()
            for (type, data) in savedItem.entries {
                item.setData(data, forType: type)
            }
            return item
        }
        if !items.isEmpty {
            pasteboard.writeObjects(items)
        }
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
        restorePasteboard()
        let current = NSPasteboard.general.string(forType: .string)
        await record(
            "clipboard restored to pre-run value",
            passed: current == savedClipboardText,
            detail: "text=\(current ?? "nil")"
        )
        writeReport(final: true)
        print("E2E UI driver finished scenario=\(scenario) passed=\(steps.allSatisfy(\.passed))")
        fflush(stdout)
        try? await Task.sleep(for: .milliseconds(150))
        NSApp.terminate(nil)
    }
}
