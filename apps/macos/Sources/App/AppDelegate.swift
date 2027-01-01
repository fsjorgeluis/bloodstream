import AppKit
import Darwin

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var engineClient: EngineClient?
    private var panelController: PanelController?
    private var hotkeyManager: HotkeyManager?
    private var statusItem: NSStatusItem?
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
        let panel = PanelController(engineClient: client)
        panelController = panel

        if let scenario = e2eScenario {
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
                outDir: outURL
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
        hotkey.onHotkey = { [weak self] timestamp in
            self?.panelController?.handleHotkey(timestamp: timestamp)
        }
        hotkeyManager = hotkey
        if !hotkey.register() {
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
        alert.informativeText = "Could not register the global hotkey (⌥Space). Another application may already be using it. Use the menu bar icon to show the panel."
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
        menu.addItem(showItem)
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
