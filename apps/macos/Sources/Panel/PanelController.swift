import AppKit
import QuartzCore

final class PanelWindow: NSPanel {
    var onCancel: (() -> Void)?
    var onSettings: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    /// Non-activating status apps have no visible Edit menu, so perform standard text-editing
    /// key equivalents directly on the panel's field editor.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function, .help])
        if modifiers == .command, let key = event.charactersIgnoringModifiers?.lowercased() {
            if key == "," {
                onSettings?()
                return true
            }
            let action: Selector?
            switch key {
            case "v": action = #selector(NSText.paste(_:))
            case "c": action = #selector(NSText.copy(_:))
            case "x": action = #selector(NSText.cut(_:))
            case "a": action = #selector(NSText.selectAll(_:))
            default: action = nil
            }
            if let action, NSApp.sendAction(action, to: nil, from: self) {
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class PanelController: NSObject, NSWindowDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    var onSettings: (() -> Void)? {
        didSet { panel.onSettings = onSettings }
    }
    private let engineClient: EngineClient
    private var preferences = LauncherPreferences.defaults
    private let panel: PanelWindow
    private let rootView: ThemeAwareRootView
    private let cardView = FlippedView()
    private let vibrancyView = NSVisualEffectView()
    private let tintOverlayView = NSView()
    private let contentView = FlippedView()
    private let searchArea: SearchAreaView
    private let hairlineView: FlowHairlineView
    private let scrollView = NSScrollView()
    private let tableView = ResultsTableView()
    private let noResultsView: NoResultsView
    private let engineErrorView: EngineErrorView
    private let flowBar: FlowBarView

    private let querySession = QuerySession()
    private var theme: PanelTheme
    private var presentation: PanelPresentation
    private var engineUnavailable = false
    private var iconCache: [String: NSImage] = [:]
    private var previousApp: NSRunningApplication?
    private var activeScreen: NSScreen?
    private var eventMonitors: [Any] = []
    private var isHiding = false
    private var isPresentingAlert = false
    private(set) var lastHotkeyTimestamp: UInt64 = 0
    private var benchmarkTextWait: (generation: Int, startNanos: UInt64, completion: (UInt64) -> Void)?
    private(set) var benchmarkFailureCount: Int = 0
    private var isUpdatingSearchFieldProgrammatically = false
    private var lastAnnouncedContent: PanelContentState?
    private var accessibilityObserver: NSObjectProtocol?

    init(engineClient: EngineClient, preferences: LauncherPreferences = .defaults) {
        let initialTheme = PanelTheme.current(
            accent: preferences.accent.panelAccent,
            appearance: preferences.appearance.panelAppearance,
            forceSolid: preferences.transparency == .solid
        )
        self.engineClient = engineClient
        self.preferences = preferences
        self.theme = initialTheme
        self.panel = PanelWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        self.rootView = ThemeAwareRootView()
        self.searchArea = SearchAreaView(theme: initialTheme)
        self.hairlineView = FlowHairlineView(theme: initialTheme)
        self.noResultsView = NoResultsView(theme: initialTheme)
        self.engineErrorView = EngineErrorView(theme: initialTheme)
        self.flowBar = FlowBarView(theme: initialTheme)
        self.presentation = PanelPresentation(
            content: .emptyQuery,
            flowBar: .emptyQuery,
            hasListArea: false,
            enterEnabled: false
        )
        super.init()
        configurePanel()
        configureContent()
        applyTheme()
        applyPresentation()
        rootView.onEffectiveAppearanceChange = { [weak self] in
            self?.refreshTheme()
        }
        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshTheme()
        }
    }

    deinit {
        if let accessibilityObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver)
        }
        removeOutsideClickMonitors()
    }

    private func configurePanel() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.delegate = self
        panel.onCancel = { [weak self] in
            self?.hidePanel(restoreFocus: true)
        }
    }

    private func configureContent() {
        rootView.frame = panel.contentRect(forFrameRect: panel.frame)
        rootView.autoresizingMask = [.width, .height]
        panel.contentView = rootView

        cardView.wantsLayer = true
        cardView.layer?.masksToBounds = true
        rootView.addSubview(cardView)

        vibrancyView.material = .hudWindow
        vibrancyView.blendingMode = .behindWindow
        vibrancyView.state = .active
        vibrancyView.wantsLayer = true
        vibrancyView.autoresizingMask = [.width, .height]
        vibrancyView.setAccessibilityElement(false)
        cardView.addSubview(vibrancyView)

        tintOverlayView.wantsLayer = true
        tintOverlayView.autoresizingMask = [.width, .height]
        tintOverlayView.setAccessibilityElement(false)
        cardView.addSubview(tintOverlayView)

        contentView.autoresizingMask = [.width, .height]
        contentView.wantsLayer = true
        cardView.addSubview(contentView)

        searchArea.textField.delegate = self
        searchArea.textField.nextKeyView = tableView
        tableView.nextKeyView = searchArea.textField
        contentView.addSubview(searchArea)

        contentView.addSubview(hairlineView)

        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.focusRingType = .none
        scrollView.horizontalScrollElasticity = .none

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("App"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.style = .plain
        tableView.rowHeight = PanelMetrics.rowHeight
        tableView.intercellSpacing = .zero
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .none
        tableView.allowsMultipleSelection = false
        tableView.allowsEmptySelection = true
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.focusRingType = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.onActivate = { [weak self] in
            self?.activateSelected()
        }
        tableView.onCancel = { [weak self] in
            self?.hidePanel(restoreFocus: true)
        }
        tableView.setAccessibilityLabel(PanelStrings.resultsAccessibilityLabel)
        scrollView.documentView = tableView
        contentView.addSubview(scrollView)

        noResultsView.isHidden = true
        contentView.addSubview(noResultsView)

        engineErrorView.isHidden = true
        contentView.addSubview(engineErrorView)

        contentView.addSubview(flowBar)

        panel.initialFirstResponder = searchArea.textField
    }

    private func refreshTheme() {
        theme = PanelTheme.current(
            accent: preferences.accent.panelAccent,
            appearance: preferences.appearance.panelAppearance,
            forceSolid: preferences.transparency == .solid
        )
        applyTheme()
        applyPresentation()
    }

    func applyPreferences(_ value: LauncherPreferences) {
        preferences = value
        refreshTheme()
    }

    private func applyTheme() {
        cardView.layer?.cornerRadius = PanelMetrics.radiusPanel
        cardView.layer?.borderWidth = PanelMetrics.borderWidth
        cardView.layer?.borderColor = theme.borderPanel.cgColor

        vibrancyView.isHidden = theme.usesOpaqueSurface
        tintOverlayView.layer?.backgroundColor = theme.surfaceEffective.cgColor

        searchArea.update(
            theme: theme,
            glyphColor: presentation.showsEngineError ? theme.error : theme.accent
        )
        hairlineView.update(theme: theme, isError: presentation.showsEngineError)
        noResultsView.update(theme: theme)
        engineErrorView.update(theme: theme)
        flowBar.update(theme: theme, state: presentation.flowBar)

        let results = querySession.results
        for row in 0..<results.count {
            if let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? ResultRowView {
                cell.setSelectedState(tableView.selectedRow == row, theme: theme)
            }
        }
        contentView.needsDisplay = true
    }

    private func applyPresentation() {
        let previous = presentation
        let next = PanelPresentation.make(session: querySession, engineUnavailable: engineUnavailable)
        presentation = next

        scrollView.isHidden = !next.showsResults
        noResultsView.isHidden = !next.showsNoResults
        engineErrorView.isHidden = !next.showsEngineError
        if case .noResults(let query) = next.content {
            noResultsView.configure(query: query, theme: theme)
        }

        searchArea.update(
            theme: theme,
            glyphColor: next.showsEngineError ? theme.error : theme.accent
        )
        hairlineView.update(theme: theme, isError: next.showsEngineError)
        flowBar.update(theme: theme, state: next.flowBar)

        updateLayout()
        tableView.reloadData()
        if next.showsResults && !querySession.results.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        } else {
            tableView.deselectAll(nil)
        }
        updateFlowBarForSelection()
        refreshVisibleRows()
        updateTableViewDocumentFrame()

        if panel.isVisible && next.content != previous.content && next.content != lastAnnouncedContent {
            announceStateIfNeeded(next.content)
        }
        lastAnnouncedContent = next.content
    }

    private func announceStateIfNeeded(_ content: PanelContentState) {
        switch content {
        case .noResults(let query):
            announce(PanelStrings.noResultsAccessibilityLabel(for: query), element: noResultsView)
        case .engineUnavailable:
            announce(PanelStrings.engineErrorAccessibilityLabel, element: engineErrorView)
        case .emptyQuery, .results:
            break
        }
    }

    private func announce(_ message: String, element: NSView) {
        NSAccessibility.post(
            element: element,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.medium.rawValue,
            ]
        )
    }

    private func refreshVisibleRows() {
        let results = querySession.results
        guard !results.isEmpty else { return }
        for row in 0..<results.count {
            if let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? ResultRowView {
                cell.setSelectedState(tableView.selectedRow == row, theme: theme)
            }
        }
    }

    private func updateFlowBarForSelection() {
        let selected = tableView.selectedRow
        let items = querySession.results
        guard selected >= 0, selected < items.count else {
            flowBar.update(theme: theme, state: presentation.flowBar)
            return
        }
        let item = items[selected]
        if item.kind == "calculator" {
            flowBar.update(theme: theme, state: item.status == "ok" ? .calculatorResult : .calculatorError)
        } else {
            flowBar.update(theme: theme, state: presentation.flowBar)
        }
    }

    private func updateLayout() {
        let screen = activeScreen ?? screenForPointer()
        let visibleFrame = screen.visibleFrame
        let cardWidth = PanelMetrics.resolvedPanelWidth(forVisibleWidth: visibleFrame.width)
        let listHeight: CGFloat
        if presentation.hasListArea {
            if presentation.showsResults {
                listHeight = PanelMetrics.listHeight(forRowCount: querySession.results.count)
            } else {
                listHeight = PanelMetrics.stateMinHeight
            }
        } else {
            listHeight = 0
        }
        let cardHeight = PanelMetrics.searchHeight
            + PanelMetrics.hairlineHeight
            + listHeight
            + PanelMetrics.footerHeight
        let windowWidth = cardWidth
        let windowHeight = cardHeight
        let cardX = visibleFrame.midX - cardWidth / 2
        let cardTop = visibleFrame.maxY - PanelMetrics.resolvedTopOffset(forVisibleHeight: visibleFrame.height)
        let windowOriginX = cardX
        let windowOriginY = cardTop - cardHeight

        let windowFrame = NSRect(x: windowOriginX, y: windowOriginY, width: windowWidth, height: windowHeight)
        if panel.isVisible {
            panel.setFrame(windowFrame, display: true)
        } else {
            panel.setFrame(windowFrame, display: false)
        }
        rootView.frame = NSRect(origin: .zero, size: windowFrame.size)
        layoutContent(cardWidth: cardWidth, cardHeight: cardHeight, listHeight: listHeight)
    }

    private func layoutContent(cardWidth: CGFloat, cardHeight: CGFloat, listHeight: CGFloat) {
        cardView.frame = rootView.bounds
        vibrancyView.frame = cardView.bounds
        tintOverlayView.frame = cardView.bounds
        contentView.frame = cardView.bounds

        searchArea.frame = NSRect(x: 0, y: 0, width: cardWidth, height: PanelMetrics.searchHeight)
        hairlineView.frame = NSRect(
            x: 0,
            y: PanelMetrics.searchHeight,
            width: cardWidth,
            height: PanelMetrics.hairlineHeight
        )

        let listY = PanelMetrics.searchHeight + PanelMetrics.hairlineHeight
        let listRect = NSRect(x: 0, y: listY, width: cardWidth, height: listHeight)
        scrollView.frame = listRect
        noResultsView.frame = listRect
        engineErrorView.frame = listRect

        flowBar.frame = NSRect(
            x: 0,
            y: listY + listHeight,
            width: cardWidth,
            height: PanelMetrics.footerHeight
        )

        searchArea.needsLayout = true
        searchArea.layoutSubtreeIfNeeded()
        updateTableViewDocumentFrame(listHeight: listHeight)
    }

    private func updateTableViewDocumentFrame(listHeight: CGFloat? = nil) {
        let visibleHeight = listHeight ?? scrollView.frame.height
        let contentWidth = max(0, scrollView.contentSize.width)
        let rowCount = querySession.results.count
        let contentHeight = max(visibleHeight, CGFloat(rowCount) * PanelMetrics.rowHeight)
        tableView.frame = NSRect(x: 0, y: 0, width: contentWidth, height: contentHeight)
        if let column = tableView.tableColumns.first {
            column.width = contentWidth
        }
    }

    func togglePanel() {
        if panel.isVisible {
            hidePanel(restoreFocus: true)
        } else {
            showPanel()
        }
    }

    func handleHotkey(timestamp: UInt64) {
        lastHotkeyTimestamp = timestamp
        togglePanel()
    }

    private var e2eSuppressResignKeyHide = false

    func e2eIsPanelVisible() -> Bool {
        panel.isVisible
    }

    func e2eSetSuppressResignKeyHide(_ suppress: Bool) {
        e2eSuppressResignKeyHide = suppress
        if suppress {
            removeOutsideClickMonitors()
        }
    }

    func e2eFlowBarState() -> PanelFlowBarState {
        let selected = tableView.selectedRow
        let items = querySession.results
        guard selected >= 0, selected < items.count else { return presentation.flowBar }
        let item = items[selected]
        if item.kind == "calculator" {
            return item.status == "ok" ? .calculatorResult : .calculatorError
        }
        return presentation.flowBar
    }

    func e2ePanelWindowNumber() -> Int {
        panel.windowNumber
    }

    func e2eThemeMatches(_ preferences: LauncherPreferences) -> Bool {
        theme.appearance == preferences.appearance.panelAppearance
            && theme.accentPreference == preferences.accent.panelAccent
            && theme.usesOpaqueSurface == (preferences.transparency == .solid || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency)
    }

    func e2eQueryText() -> String {
        querySession.currentText
    }

    func e2eResults() -> [AppResult] {
        querySession.results
    }

    func e2eGeneration() -> Int {
        querySession.generation
    }

    func e2eAcceptedGeneration() -> Int {
        querySession.acceptedGeneration
    }

    func e2eDisplayState() -> QueryDisplayState {
        querySession.displayState
    }

    func e2eSelectedRow() -> Int {
        tableView.selectedRow
    }

    func e2ePresentation() -> PanelPresentation {
        presentation
    }

    /// Drives the real search-field delegate path used by typing and returns the query generation.
    @discardableResult
    func e2eSetSearchText(_ text: String) -> Int {
        searchArea.textField.stringValue = text
        controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: searchArea.textField))
        return querySession.generation
    }

    func e2eMoveSelection(by delta: Int) {
        moveSelection(by: delta)
    }

    func e2eActivateSelected() {
        activateSelected()
    }

    func e2eCancel() {
        panel.onCancel?()
    }

    func e2eSnapshotPNG(to path: String) -> Bool {
        guard let view = panel.contentView else { return false }
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0,
              let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return false }
        view.cacheDisplay(in: bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path), options: .atomic)) != nil
    }

    func benchmarkHide() {
        hidePanel(restoreFocus: false)
    }

    func benchmarkClearSearchFocus() {
        panel.makeFirstResponder(nil)
    }

    /// Exercises the same hotkey handler -> show path used by the global hotkey, excluding
    /// OS-level hotkey delivery, and forces a layout/display pass before returning.
    func benchmarkShowLatency() -> UInt64 {
        let start = DispatchTime.now().uptimeNanoseconds
        handleHotkey(timestamp: start)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        let end = DispatchTime.now().uptimeNanoseconds
        return end >= start ? end - start : 0
    }

    func benchmarkSetText(_ text: String, completion: @escaping (UInt64) -> Void) {
        let start = DispatchTime.now().uptimeNanoseconds
        isUpdatingSearchFieldProgrammatically = true
        searchArea.textField.stringValue = text
        isUpdatingSearchFieldProgrammatically = false
        guard let update = querySession.textChanged(text) else {
            applyPresentation()
            completion(0)
            return
        }
        benchmarkTextWait = (update.generation, start, completion)
        sendQuery(update)
    }

    func showPanel() {
        if panel.isVisible {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(searchArea.textField)
            return
        }
        if let frontmost = NSWorkspace.shared.frontmostApplication,
           frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = frontmost
        } else {
            previousApp = nil
        }

        activeScreen = screenForPointer()
        _ = querySession.textChanged("")
        isUpdatingSearchFieldProgrammatically = true
        searchArea.textField.stringValue = ""
        isUpdatingSearchFieldProgrammatically = false
        lastAnnouncedContent = nil
        refreshTheme()
        updateLayout()

        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        panel.makeFirstResponder(searchArea.textField)
        installOutsideClickMonitors()
        runRevealAndPulse()
        if presentation.showsEngineError {
            announce(PanelStrings.engineErrorAccessibilityLabel, element: engineErrorView)
            lastAnnouncedContent = presentation.content
        } else if case .noResults(let query) = presentation.content {
            announce(PanelStrings.noResultsAccessibilityLabel(for: query), element: noResultsView)
            lastAnnouncedContent = presentation.content
        }
    }

    private func runRevealAndPulse() {
        guard theme.motionEnabled else { return }
        if theme.revealDuration > 0 {
            let reveal = CABasicAnimation(keyPath: "opacity")
            reveal.fromValue = 0.0
            reveal.toValue = 1.0
            reveal.duration = theme.revealDuration
            reveal.timingFunction = CAMediaTimingFunction(name: .easeOut)
            contentView.layer?.add(reveal, forKey: "bloodstream.reveal")
        }
        searchArea.glyph.pulseOnce(theme: theme)
    }

    func hidePanel(restoreFocus: Bool) {
        guard panel.isVisible, !isHiding else { return }
        isHiding = true
        defer { isHiding = false }
        removeOutsideClickMonitors()
        panel.orderOut(nil)
        activeScreen = nil
        let appToRestore = previousApp
        previousApp = nil
        if restoreFocus, let appToRestore, !appToRestore.isTerminated, !appToRestore.isActive {
            appToRestore.activate(options: [])
        }
    }

    func engineBecameReady() {
        engineUnavailable = false
        guard panel.isVisible else {
            applyPresentation()
            return
        }
        if let request = querySession.currentRequest() {
            applyPresentation()
            sendQuery(request)
        } else {
            applyPresentation()
        }
    }

    func engineDidFail() {
        engineUnavailable = true
        if panel.isVisible {
            applyPresentation()
        }
    }

    private func screenForPointer() -> NSScreen {
        let pointer = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }

    private func installOutsideClickMonitors() {
        removeOutsideClickMonitors()
        if e2eSuppressResignKeyHide { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            guard let self else { return event }
            guard !self.isPresentingAlert else { return event }
            if self.panel.isVisible && event.window !== self.panel {
                self.hidePanel(restoreFocus: false)
            }
            return event
        }) {
            eventMonitors.append(local)
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, !self.isPresentingAlert else { return }
                self.hidePanel(restoreFocus: false)
            }
        }) {
            eventMonitors.append(global)
        }
    }

    private func removeOutsideClickMonitors() {
        for monitor in eventMonitors {
            NSEvent.removeMonitor(monitor)
        }
        eventMonitors.removeAll()
    }

    func windowDidResignKey(_ notification: Notification) {
        if isHiding || isPresentingAlert || e2eSuppressResignKeyHide { return }
        hidePanel(restoreFocus: false)
    }

    func controlTextDidChange(_ obj: Notification) {
        if isUpdatingSearchFieldProgrammatically { return }
        let text = searchArea.textField.stringValue
        if let update = querySession.textChanged(text) {
            sendQuery(update)
        } else {
            applyPresentation()
        }
    }

    private func sendQuery(_ request: QueryUpdate) {
        searchArea.glyph.pulseOnce(theme: theme)
        engineClient.queryApps(text: request.text, limit: 20) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let items):
                if self.querySession.accept(generation: request.generation, items: items) {
                    self.applyPresentation()
                    self.finishBenchmarkTextIfNeeded(generation: request.generation)
                }
            case .failure(let error):
                if let wait = self.benchmarkTextWait, wait.generation == request.generation {
                    self.benchmarkFailureCount += 1
                }
                if request.generation == self.querySession.generation {
                    switch error {
                    case .notReady, .stopped, .exited, .engineNotFound, .launchFailed, .protocolMismatch, .handshakeFailed:
                        self.engineUnavailable = true
                    case .rpcError, .invalidResponse, .encodingFailed:
                        break
                    }
                    self.applyPresentation()
                    self.finishBenchmarkTextIfNeeded(generation: request.generation)
                }
            }
        }
    }

    private func finishBenchmarkTextIfNeeded(generation: Int) {
        guard let wait = benchmarkTextWait, wait.generation == generation else { return }
        benchmarkTextWait = nil
        panel.contentView?.layoutSubtreeIfNeeded()
        tableView.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        let end = DispatchTime.now().uptimeNanoseconds
        wait.completion(end >= wait.startNanos ? end - wait.startNanos : 0)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.moveUp(_:)) {
            moveSelection(by: -1)
            return true
        }
        if commandSelector == #selector(NSResponder.moveDown(_:)) {
            moveSelection(by: 1)
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            activateSelected()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            hidePanel(restoreFocus: true)
            return true
        }
        return false
    }

    private func moveSelection(by delta: Int) {
        let count = querySession.results.count
        guard let next = PanelSelection.clamped(current: tableView.selectedRow, delta: delta, count: count) else {
            return
        }
        tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
        tableView.scrollRowToVisible(next)
        refreshVisibleRows()
    }

    private func activateSelected() {
        guard presentation.enterEnabled else { return }
        let row = tableView.selectedRow
        let current = querySession.results
        guard row >= 0, row < current.count else { return }
        let app = current[row]
        let selectedAction = SelectedResultAction.resolve(app)
        if case .copy(let value) = selectedAction {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
            return
        }
        guard case .run(let id, let action) = selectedAction else { return }
        engineClient.runAction(id: id, action: action) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let effect):
                self.hidePanel(restoreFocus: false)
                guard effect.kind == "open" else {
                    self.showErrorAlert("Unsupported action: \(effect.kind)")
                    return
                }
                let url = URL(fileURLWithPath: effect.value)
                if !NSWorkspace.shared.open(url) {
                    self.showErrorAlert("Could not open \(effect.value)")
                }
            case .failure(let error):
                self.showErrorAlert(error.displayMessage)
            }
        }
    }

    func showEngineError(_ message: String) {
        showErrorAlert(message)
    }

    private func showErrorAlert(_ message: String) {
        isPresentingAlert = true
        defer { isPresentingAlert = false }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Bloodstream"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
        if panel.isVisible {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(searchArea.textField)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        querySession.results.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let results = querySession.results
        guard row >= 0, row < results.count else { return nil }
        let app = results[row]
        let cell: ResultRowView
        if let reused = tableView.makeView(withIdentifier: NSUserInterfaceItemIdentifier("AppRow"), owner: self) as? ResultRowView {
            cell = reused
        } else {
            cell = ResultRowView(frame: .zero)
            cell.identifier = NSUserInterfaceItemIdentifier("AppRow")
        }
        let isCalculator = app.kind == "calculator"
        let iconName = app.status == "error" ? "exclamationmark.triangle" : "function"
        let rowIcon = isCalculator
            ? (NSImage(systemSymbolName: iconName, accessibilityDescription: nil) ?? NSImage(size: NSSize(width: PanelMetrics.iconSize, height: PanelMetrics.iconSize)))
            : icon(for: app.path)
        rowIcon.size = NSSize(width: PanelMetrics.iconSize, height: PanelMetrics.iconSize)
        cell.configure(
            with: app,
            displayTitle: displayTitle(for: app),
            icon: rowIcon,
            theme: theme,
            isSelected: tableView.selectedRow == row
        )
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let selected = tableView.selectedRow
        let results = querySession.results
        for row in 0..<results.count {
            if let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? ResultRowView {
                cell.setSelectedState(selected == row, theme: theme)
            }
        }
        if selected >= 0 {
            tableView.scrollRowToVisible(selected)
        }
        updateFlowBarForSelection()
    }

    private func displayTitle(for result: AppResult) -> String {
        guard result.kind == "calculator", result.status == "ok", let copyValue = result.copyValue,
              let value = Double(copyValue) else {
            if result.kind == "calculator" { return result.title }
            return LocalizedAppName.displayTitle(forAppAtPath: result.path, fallback: result.title)
        }
        let formatter = NumberFormatter()
        formatter.locale = .current
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.maximumSignificantDigits = 12
        formatter.minimumSignificantDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? result.title
    }

    private func icon(for path: String) -> NSImage {
        if let cached = iconCache[path] {
            return cached
        }
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: PanelMetrics.iconSize, height: PanelMetrics.iconSize)
        iconCache[path] = image
        return image
    }
}
