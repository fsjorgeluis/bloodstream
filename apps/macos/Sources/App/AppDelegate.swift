import AppKit
import Darwin

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var engineClient: EngineClient?
    private var panelController: PanelController?
    private var hotkeyManager: HotkeyManager?
    private var statusItem: NSStatusItem?
    private weak var showPanelMenuItem: NSMenuItem?
    private var preferencesStore: LauncherPreferencesStore?
    private var settingsWindowController: SettingsWindowController?
    private var loginItemService: LoginItemServicing = MainAppLoginItemService()
    private var failureAlertShown = false
    private let launchStartNanos = DispatchTime.now().uptimeNanoseconds
    private let benchmarkMode = CommandLine.arguments.contains("--benchmark-panel")
        || ProcessInfo.processInfo.environment["BLOODSTREAM_BENCH_MODE"] == "panel"
    private var benchmarkStarted = false
    private let e2eScenario: String? = {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--e2e"), index + 1 < args.count else { return nil }
        let value = args[index + 1]
        return value.isEmpty ? nil : value
    }()
    private var e2eDriver: UIE2EDriver?

    private var isE2EMode: Bool { e2eScenario != nil }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if !isE2EMode {
            setupStatusItem()
        }

        let client = EngineClient(engineURL: EngineClient.defaultEngineURL())
        engineClient = client
        let preferencesStore = LauncherPreferencesStore(dataDirectory: LauncherPreferencesStore.defaultDataDirectory())
        self.preferencesStore = preferencesStore
        let panel = PanelController(engineClient: client)
        panel.applyPreferences(preferencesStore.load())
        panel.onSettings = { [weak self] in self?.showSettings() }
        panelController = panel

        if let scenario = e2eScenario {
            let fakeLoginService = E2ELoginItemService()
            loginItemService = fakeLoginService
            let env = ProcessInfo.processInfo.environment
            if let isolationError = E2EIsolation.validationError(environment: env) {
                let message = "Bloodstream E2E startup refused: \(isolationError)\n"
                FileHandle.standardError.write(Data(message.utf8))
                exit(2)
            }
            guard let isolatedDefaults = AppDefaults.isolated(environment: env),
                  let outPath = env[E2EIsolation.outDirKey], !outPath.isEmpty else {
                FileHandle.standardError.write(Data("Bloodstream E2E startup refused: missing isolated defaults/output\n".utf8))
                exit(2)
            }
            let outURL = URL(fileURLWithPath: outPath, isDirectory: true)
            try? FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)
            let driver = UIE2EDriver(
                panel: panel,
                engineClient: client,
                scenario: scenario,
                defaults: isolatedDefaults,
                outDir: outURL,
                openSettings: { [weak self] in self?.showSettings() },
                settingsIsKeyWindow: { [weak self] in self?.settingsWindowController?.e2eIsKeyWindow() == true },
                updateSettings: { [weak self] value in self?.settingsWindowController?.e2eApply(value) == true },
                setLoginItemEnabled: { [weak self] enabled in self?.settingsWindowController?.e2eSetLoginItemEnabled(enabled) == true },
                loginItemEnabled: { [weak self] in self?.settingsWindowController?.e2eLoginItemEnabled() == true }
            )
            e2eDriver = driver
            client.onReady = { [weak self] in
                self?.failureAlertShown = false
                self?.e2eDriver?.engineBecameReady()
            }
            client.onFailure = { [weak self] error, _ in
                self?.e2eDriver?.engineFailed(error)
            }
            driver.begin()
            client.start()
            return
        }

        client.onReady = { [weak self] in
            guard let self else { return }
            self.failureAlertShown = false
            if self.benchmarkMode && !self.benchmarkStarted {
                self.benchmarkStarted = true
                self.runPanelBenchmark()
            } else {
                self.panelController?.engineBecameReady()
            }
        }
        client.onFailure = { [weak self] error, consecutive in
            self?.handleEngineFailure(error, consecutive: consecutive)
        }

        let hotkey = HotkeyManager()
        hotkeyManager = hotkey
        hotkey.onHotkey = { [weak self] timestamp in
            self?.panelController?.handleHotkey(timestamp: timestamp)
        }
        let saved = preferencesStore.load()
        let savedShortcut = LauncherShortcut(keyCode: saved.hotkeyKeyCode, modifiers: saved.hotkeyModifiers)
        if !hotkey.register(shortcut: savedShortcut) {
            DispatchQueue.main.async { [weak self] in
                self?.showHotkeyRegistrationFailure()
            }
        }

        client.start()
    }

    private func showHotkeyRegistrationFailure() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Bloodstream"
        alert.informativeText = "Could not register the saved global shortcut. Another application may already be using it. Use the menu bar icon to show the panel and open Settings."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Bloodstream")
            image?.isTemplate = true
            button.image = image
            button.setAccessibilityLabel("Bloodstream")
        }
        let menu = NSMenu()
        let showItem = NSMenuItem(title: "Show Panel", action: #selector(showPanelFromMenu), keyEquivalent: "")
        showItem.target = self
        let current = LauncherPreferencesStore(dataDirectory: LauncherPreferencesStore.defaultDataDirectory()).load()
        showItem.title = "Show Panel (\(LauncherShortcut(keyCode: current.hotkeyKeyCode, modifiers: current.hotkeyModifiers).displayString))"
        showPanelMenuItem = showItem
        menu.addItem(showItem)
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitFromMenu), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)
        item.menu = menu
        statusItem = item
    }

    @objc private func showPanelFromMenu() {
        panelController?.showPanel()
    }

    @objc private func showSettings() {
        panelController?.hidePanel(restoreFocus: false)
        guard let preferencesStore else { return }
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(store: preferencesStore, onChange: { [weak self] value in
                guard let self else { return false }
                if let hotkey = self.hotkeyManager,
                   !hotkey.prepareReconfigure(to: LauncherShortcut(keyCode: value.hotkeyKeyCode,
                                                                   modifiers: value.hotkeyModifiers)) { return false }
                self.panelController?.applyPreferences(value)
                self.showPanelMenuItem?.title = "Show Panel (\(LauncherShortcut(keyCode: value.hotkeyKeyCode, modifiers: value.hotkeyModifiers).displayString))"
                return true
            }, onChangeCommitted: { [weak self] committed in
                guard let hotkey = self?.hotkeyManager else { return }
                if committed { _ = hotkey.commitReconfigure() }
                else { hotkey.cancelReconfigure() }
            }, onCaptureChanged: { [weak self] isCapturing in
                self?.hotkeyManager?.setCapturing(isCapturing)
            }, loginService: loginItemService)
        }
        settingsWindowController?.present()
    }

    func e2eOpenSettings() { showSettings() }

    func e2eUpdateSettings(_ value: LauncherPreferences) -> Bool {
        settingsWindowController?.e2eApply(value) == true
    }

    @objc private func quitFromMenu() {
        quit()
    }

    func quit() {
        engineClient?.stop()
        hotkeyManager?.unregister()
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        engineClient?.stop()
        hotkeyManager?.unregister()
    }

    private func runPanelBenchmark() {
        guard let panel = panelController else { return }
        let env = ProcessInfo.processInfo.environment
        let runs = max(1, Int(env["BLOODSTREAM_BENCH_RUNS"] ?? "100") ?? 100)
        let soakSeconds = max(0.0, Double(env["BLOODSTREAM_BENCH_SECONDS"] ?? "0") ?? 0.0)
        let soakMode = soakSeconds > 0
        // Long UI soak keeps the panel visible and paces text queries instead of repeating
        // panel order/focus churn, which stresses macOS WindowServer/CursorUIViewService.
        let soakIntervalSeconds = max(0.05, (Double(env["BLOODSTREAM_BENCH_INTERVAL_MS"] ?? "250") ?? 250.0) / 1000.0)
        let outputPath = env["BLOODSTREAM_BENCH_OUT"]
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("bloodstream-bench-panel.jsonl").path
        let url = URL(fileURLWithPath: outputPath)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: outputPath, contents: nil)
        guard let handle = try? FileHandle(forWritingTo: url) else {
            panel.showEngineError("Could not open benchmark output: \(outputPath)")
            quit()
            return
        }

        func writeRecord(_ record: [String: Any]) {
            guard let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]) else { return }
            var line = data
            line.append(0x0A)
            handle.write(line)
        }

        writeRecord([
            "type": "benchmark",
            "mode": "panel",
            "runs": runs,
            "soak_seconds": soakSeconds,
        ])
        let benchmarkStart = DispatchTime.now().uptimeNanoseconds
        let deadline = soakSeconds > 0 ? benchmarkStart + UInt64(soakSeconds * 1_000_000_000) : UInt64.max
        var completed = 0
        var firstFrameRecorded = false
        let textQueries = ["term", "cal"]

        func elapsedSeconds() -> Double {
            Double(DispatchTime.now().uptimeNanoseconds - benchmarkStart) / 1_000_000_000.0
        }

        func finish() {
            writeRecord([
                "type": "done",
                "iterations": completed,
                "elapsed_s": elapsedSeconds(),
                "failures": panel.benchmarkFailureCount,
            ])
            try? handle.close()
            panel.benchmarkHide()
            quit()
        }

        func runIteration(_ index: Int) {
            if soakMode {
                if DispatchTime.now().uptimeNanoseconds >= deadline {
                    finish()
                    return
                }
            } else if index >= runs {
                finish()
                return
            }
            let shouldShowPanel = !soakMode || index == 0
            if shouldShowPanel {
                panel.benchmarkHide()
                let showLatency = panel.benchmarkShowLatency()
                writeRecord(["type": "show", "iteration": index, "latency_ns": showLatency])
                if !firstFrameRecorded {
                    firstFrameRecorded = true
                    let elapsed = DispatchTime.now().uptimeNanoseconds - self.launchStartNanos
                    writeRecord(["type": "first_frame", "latency_ns": elapsed])
                }
                if soakMode {
                    // Keep the panel visible for the soak and keep the search field out of the
                    // field-editor cursor path; the programmatic text-change path still runs.
                    panel.benchmarkClearSearchFocus()
                }
            }
            let query = textQueries[index % textQueries.count]
            panel.benchmarkSetText(query) { latency in
                writeRecord([
                    "type": "text",
                    "iteration": index,
                    "query": query,
                    "latency_ns": latency,
                ])
                completed += 1
                if soakMode {
                    DispatchQueue.main.asyncAfter(deadline: .now() + soakIntervalSeconds) {
                        runIteration(index + 1)
                    }
                } else {
                    panel.benchmarkHide()
                    DispatchQueue.main.async {
                        runIteration(index + 1)
                    }
                }
            }
        }

        DispatchQueue.main.async {
            panel.benchmarkHide()
            runIteration(0)
        }
    }

    private func handleEngineFailure(_ error: EngineError, consecutive: Int) {
        panelController?.engineDidFail()
        var shouldAlert = false
        if case .protocolMismatch = error {
            if !failureAlertShown {
                failureAlertShown = true
                shouldAlert = true
            }
        } else if consecutive >= 3 && !failureAlertShown {
            failureAlertShown = true
            shouldAlert = true
        }
        guard shouldAlert else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let panel = self.panelController {
                panel.showEngineError(error.displayMessage)
            } else {
                let alert = NSAlert()
                alert.alertStyle = .critical
                alert.messageText = "Bloodstream"
                alert.informativeText = error.displayMessage
                alert.addButton(withTitle: "OK")
                alert.runModal()
            }
        }
    }
}
