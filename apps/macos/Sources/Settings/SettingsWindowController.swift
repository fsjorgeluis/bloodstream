import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController {
    private let store: LauncherPreferencesStore
    private let prepareShortcut: (LauncherShortcut) -> Bool
    private let onChange: (LauncherPreferences) -> Bool
    private let onChangeCommitted: (Bool) -> Void
    private let loginService: LoginItemServicing
    private var preferences: LauncherPreferences

    init(
        store: LauncherPreferencesStore,
        prepareShortcut: @escaping (LauncherShortcut) -> Bool,
        onChange: @escaping (LauncherPreferences) -> Bool,
        onChangeCommitted: @escaping (Bool) -> Void = { _ in },
        onCaptureChanged: @escaping (Bool) -> Void,
        loginService: LoginItemServicing = MainAppLoginItemService()
    ) {
        self.store = store
        self.prepareShortcut = prepareShortcut
        self.onChange = onChange
        self.onChangeCommitted = onChangeCommitted
        self.loginService = loginService
        self.preferences = store.load()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Settings"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 720, height: 480)
        super.init(window: window)
        window.contentView = NSHostingView(rootView: SettingsForm(
            preferences: preferences,
            loginService: loginService,
            onChange: { [weak self] value, retryShortcutRegistration in
                guard let self else { return false }
                let committed = PreferenceChangeTransaction.commit(
                    previous: self.preferences,
                    candidate: value,
                    retryShortcutRegistration: retryShortcutRegistration,
                    prepareShortcut: prepareShortcut,
                    activate: onChange,
                    persist: { try self.store.save($0) }
                )
                if committed { self.preferences = value }
                else { NSSound.beep() }
                self.onChangeCommitted(committed)
                return committed
            },
            onCaptureChanged: onCaptureChanged
        ))
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func present() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func e2eIsKeyWindow() -> Bool { window?.isKeyWindow == true }
    func e2eSetLoginItemEnabled(_ enabled: Bool) -> Bool {
        guard let fake = loginService as? E2ELoginItemService else { return false }
        try? fake.setEnabled(enabled)
        return true
    }
    func e2eLoginItemEnabled() -> Bool { loginService.state == .enabled }

    @discardableResult
    func e2eApply(_ value: LauncherPreferences) -> Bool {
        let committed = PreferenceChangeTransaction.commit(
            previous: preferences,
            candidate: value,
            prepareShortcut: prepareShortcut,
            activate: onChange,
            persist: { try store.save($0) }
        )
        if committed { preferences = value }
        onChangeCommitted(committed)
        return committed
    }
}

private enum SettingsSection: String, CaseIterable, Identifiable {
    case appearance = "Appearance"
    case startup = "Startup"
    case shortcuts = "Shortcuts"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .appearance: "circle.lefthalf.filled"
        case .startup: "power"
        case .shortcuts: "command"
        }
    }
    var subtitle: String {
        switch self {
        case .appearance: "Surface and color"
        case .startup: "Ready when you sign in"
        case .shortcuts: "Launcher and Spotlight"
        }
    }
}

private struct SettingsForm: View {
    @State var preferences: LauncherPreferences
    let loginService: LoginItemServicing
    private let loginControl: LoginItemControlModel
    @State private var section: SettingsSection = .appearance
    @State private var isCapturingShortcut = false
    @State private var shortcutError: String?
    @State private var spotlightGuidanceVisible = false
    @State private var loginItemState: LoginItemState = .disabled
    @State private var loginMessage: String?
    let onChange: (LauncherPreferences, Bool) -> Bool
    let onCaptureChanged: (Bool) -> Void

    init(
        preferences: LauncherPreferences,
        loginService: LoginItemServicing,
        onChange: @escaping (LauncherPreferences, Bool) -> Bool,
        onCaptureChanged: @escaping (Bool) -> Void
    ) {
        _preferences = State(initialValue: preferences)
        self.loginService = loginService
        self.loginControl = LoginItemControlModel(service: loginService)
        self.onChange = onChange
        self.onCaptureChanged = onCaptureChanged
        _loginItemState = State(initialValue: loginService.state)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Color(nsColor: .separatorColor).opacity(0.55)).frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    pageHeader
                    switch section {
                    case .appearance: appearancePage
                    case .startup: startupPage
                    case .shortcuts: shortcutsPage
                    }
                }
                .padding(.horizontal, 34)
                .padding(.top, 30)
                .padding(.bottom, 28)
                .frame(maxWidth: 620, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 720, minHeight: 480)
        .tint(Color(nsColor: .controlAccentColor))
        .onAppear { refreshLoginState() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshLoginState()
        }
        .onDisappear {
            if isCapturingShortcut { stopCapture() }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                SettingsPulseMark(size: 24)
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Bloodstream")
                        .font(.system(size: 14, weight: .semibold))
                    Text("SETTINGS")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .tracking(1.3)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 30)

            VStack(spacing: 5) {
                ForEach(SettingsSection.allCases) { item in
                    Button {
                        if item != .shortcuts && isCapturingShortcut { stopCapture() }
                        section = item
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 14, weight: .medium))
                                .frame(width: 18)
                            Text(item.rawValue)
                                .font(.system(size: 13, weight: section == item ? .semibold : .medium))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(section == item ? Color.primary : Color.secondary)
                        .padding(.horizontal, 12)
                        .frame(height: 37)
                        .background {
                            if section == item {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(nsColor: .controlAccentColor).opacity(0.12))
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(Color(nsColor: .controlAccentColor))
                                            .frame(width: 3, height: 18).padding(.leading, 1)
                                    }
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(section == item ? .isSelected : [])
                }
            }
            .padding(.horizontal, 12)

            Spacer()
            HStack(spacing: 7) {
                Circle().fill(Color(nsColor: .controlAccentColor)).frame(width: 6, height: 6)
                Text("Preferences stay on this Mac")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(width: 190)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.78))
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(section.rawValue)
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .tracking(-0.45)
            Text(section.subtitle)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 1)
    }

    private var appearancePage: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCard(title: "Launcher appearance", subtitle: "Changes apply to the launcher as you make them.") {
                SettingsChoiceRow(title: "Appearance", detail: "Follow macOS or choose a fixed mode.") {
                    Picker("Theme", selection: binding(\.appearance)) {
                        Text("System").tag(LauncherAppearance.system)
                        Text("Light").tag(LauncherAppearance.light)
                        Text("Dark").tag(LauncherAppearance.dark)
                    }
                    .labelsHidden().pickerStyle(.segmented).frame(width: 198)
                }
                cardDivider
                SettingsChoiceRow(title: "Accent", detail: "Color used for the pulse and active selection.") {
                    Picker("Accent", selection: binding(\.accent)) {
                        Text("Indigo").tag(LauncherAccent.indigo)
                        Text("Neutral").tag(LauncherAccent.neutral)
                        Text("System").tag(LauncherAccent.system)
                    }
                    .labelsHidden().pickerStyle(.segmented).frame(width: 198)
                }
                cardDivider
                SettingsChoiceRow(title: "Surface", detail: "Use a fully opaque launcher background.") {
                    Picker("Surface", selection: binding(\.transparency)) {
                        Text("Translucent").tag(LauncherTransparency.translucent)
                        Text("Solid").tag(LauncherTransparency.solid)
                    }
                    .labelsHidden().pickerStyle(.segmented).frame(width: 198)
                }
            }

            SettingsCard(title: "Live preview", subtitle: "A small sample of the launcher’s search, selection, and flow bar.") {
                LauncherSettingsPreview(preferences: preferences)
            }
        }
    }

    private var startupPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCard(title: "At login", subtitle: "Have Bloodstream ready when you sign in.") {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Start Bloodstream at login")
                            .font(.system(size: 13, weight: .semibold))
                        Text(loginStatusText)
                            .font(.system(size: 11.5))
                            .foregroundStyle(loginItemState == .unavailable ? Color.orange : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 10)
                    Toggle("Start Bloodstream at login", isOn: Binding(
                        get: { loginItemState == .enabled || loginItemState == .requiresApproval },
                        set: { setLoginItemEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel("Start Bloodstream at login")
                }
                if loginItemState == .requiresApproval || loginItemState == .unavailable || loginMessage != nil {
                    cardDivider
                    HStack(alignment: .center) {
                        Label(loginItemState == .requiresApproval ? "Waiting for macOS approval" : "Login item needs attention",
                              systemImage: loginItemState == .requiresApproval ? "clock" : "exclamationmark.circle")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(loginItemState == .unavailable ? Color.orange : Color.secondary)
                        Spacer()
                        Button("Open Login Items…") { loginControl.openLoginItems() }
                            .buttonStyle(.link)
                            .font(.system(size: 11, weight: .medium))
                    }
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(Color(nsColor: .controlAccentColor))
                Text("Bloodstream starts in the menu bar. Your saved shortcut is ready without opening a window.")
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 11.5))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
        }
    }

    private var shortcutsPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCard(title: "Global", subtitle: "Shortcuts available from any app.") {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Show Bloodstream")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Toggle the launcher panel")
                            .font(.system(size: 11.5)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    ShortcutKeycaps(shortcut: currentShortcut)
                    ShortcutRecorder(
                        isCapturing: isCapturingShortcut,
                        buttonTitle: "Change",
                        onBegin: {
                            shortcutError = nil
                            isCapturingShortcut = true
                            onCaptureChanged(true)
                        },
                        onShortcut: { shortcut in
                            var next = preferences
                            next.hotkeyKeyCode = shortcut.keyCode
                            next.hotkeyModifiers = shortcut.modifiers
                            if onChange(next, true) {
                                preferences = next
                                shortcutError = nil
                                stopCapture()
                            } else {
                                shortcutError = "That shortcut is unavailable. Your current shortcut is still active."
                            }
                        },
                        onCancel: { stopCapture() },
                        onError: { shortcutError = $0 }
                    )
                }
                if let shortcutError {
                    inlineMessage(shortcutError, symbol: "exclamationmark.circle", color: .orange)
                }
                cardDivider
                HStack {
                    Text("Default shortcut").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                    Text("⌥ Space")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
                    Spacer()
                    Button("Reset") { resetShortcut() }
                        .buttonStyle(.link).font(.system(size: 11.5, weight: .medium))
                }
            }

            SettingsCard(title: "Spotlight", subtitle: "Set up a matching shortcut in macOS Keyboard Shortcuts.") {
                Text("Bloodstream leaves Spotlight’s system shortcut unchanged. After you change it in macOS, record the same combination here.")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Open macOS Keyboard Shortcuts…") {
                        spotlightGuidanceVisible = true
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }
                if spotlightGuidanceVisible {
                    inlineMessage("In System Settings, open Keyboard Shortcuts → Spotlight and change or turn off ‘Show Spotlight search’. Return here and record that same shortcut. To restore Spotlight, return to that page and restore its previous setting.", symbol: "arrow.uturn.backward", color: .secondary)
                }
            }
        }
    }

    private var currentShortcut: LauncherShortcut {
        LauncherShortcut(keyCode: preferences.hotkeyKeyCode, modifiers: preferences.hotkeyModifiers)
    }

    private var cardDivider: some View {
        Rectangle().fill(Color(nsColor: .separatorColor).opacity(0.55)).frame(height: 1)
    }

    private var loginStatusText: String {
        if let loginMessage { return loginMessage }
        switch loginItemState {
        case .enabled: return "Enabled. Bloodstream will open quietly after you sign in."
        case .disabled: return "Off. Bloodstream opens when you start it."
        case .requiresApproval: return "Requested. macOS needs your approval before it can start Bloodstream."
        case .unavailable: return "macOS can’t locate this app as a login item. Open Login Items to review its status."
        }
    }

    private func binding<Value: Equatable>(_ keyPath: WritableKeyPath<LauncherPreferences, Value>) -> Binding<Value> {
        Binding(
            get: { preferences[keyPath: keyPath] },
            set: { value in
                var next = preferences
                next[keyPath: keyPath] = value
                if onChange(next, false) { preferences = next }
            }
        )
    }

    private func setLoginItemEnabled(_ enabled: Bool) {
        loginMessage = nil
        switch loginControl.setEnabled(enabled) {
        case .updated(let state):
            loginItemState = state
            if state == .requiresApproval { loginMessage = "Requested. Approve Bloodstream in System Settings → General → Login Items." }
            else if enabled && state != .enabled { loginMessage = "macOS did not enable Bloodstream. Review Login Items and try again." }
        case .busy(let state):
            loginItemState = state
            loginMessage = "A login item change is already in progress."
        case .failed(let state, let reason):
            loginItemState = state
            loginMessage = "macOS couldn’t update this setting: \(reason)"
        }
    }

    private func refreshLoginState() {
        loginItemState = loginControl.refresh()
        if loginItemState == .requiresApproval {
            loginMessage = "Requested. Approve Bloodstream in System Settings → General → Login Items."
        } else if loginItemState == .unavailable {
            loginMessage = "macOS can’t locate this app as a login item. Open Login Items to review its status."
        } else {
            loginMessage = nil
        }
    }

    private func resetShortcut() {
        var next = preferences
        next.hotkeyKeyCode = LauncherShortcut.defaultValue.keyCode
        next.hotkeyModifiers = LauncherShortcut.defaultValue.modifiers
        if onChange(next, true) {
            preferences = next
            shortcutError = nil
        } else {
            shortcutError = "Could not reset the shortcut. Your current shortcut is still active."
        }
    }

    private func stopCapture() {
        isCapturingShortcut = false
        onCaptureChanged(false)
    }

    private func inlineMessage(_ message: String, symbol: String, color: Color) -> some View {
        Label(message, systemImage: symbol)
            .font(.system(size: 11.5))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 2)
    }
}

private struct SettingsCard<Content: View>: View {
    let title: String
    let subtitle: String
    let content: Content

    init(title: String, subtitle: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(subtitle).font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            VStack(spacing: 12) { content }
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.48), lineWidth: 1)
                }
        }
    }
}

private struct ShortcutKeycaps: View {
    let shortcut: LauncherShortcut

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(shortcut.displayComponents.indices), id: \.self) { index in
                let component = shortcut.displayComponents[index]
                Text(component)
                    .font(.system(size: component == "Space" ? 9.5 : 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.primary.opacity(0.82))
                    .padding(.horizontal, component == "Space" ? 7 : 6)
                    .frame(height: 27)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.75)
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Current shortcut: \(shortcut.displayString)")
    }
}

private struct SettingsChoiceRow<Control: View>: View {
    let title: String
    let detail: String
    let control: Control

    init(title: String, detail: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            control
        }
    }
}

private struct SettingsPulseMark: NSViewRepresentable {
    var color: NSColor = .controlAccentColor
    var size: CGFloat = 16

    func makeNSView(context: Context) -> PulseGlyphView {
        PulseGlyphView(color: color, size: size)
    }

    func updateNSView(_ view: PulseGlyphView, context: Context) {
        view.update(color: color)
    }
}

private struct LauncherSettingsPreview: View {
    let preferences: LauncherPreferences
    @Environment(\.colorScheme) private var colorScheme

    private var theme: PanelTheme {
        PanelTheme(
            appearance: preferences.appearance.panelAppearance,
            systemIsDark: colorScheme == .dark,
            reduceTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency,
            accent: preferences.accent.panelAccent,
            forceSolid: preferences.transparency == .solid
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                SettingsPulseMark(color: theme.accent).frame(width: 17, height: 17)
                Text("Search applications…")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(Color(nsColor: theme.textSecondary))
                Spacer()
                Text("⌥ Space")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color(nsColor: theme.textTertiary))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color(nsColor: theme.keycapFill), in: RoundedRectangle(cornerRadius: 5))
            }
            .padding(.horizontal, 15)
            .frame(height: 48)

            LinearGradient(
                colors: [Color(nsColor: theme.accent).opacity(0.55), Color(nsColor: theme.accent).opacity(0)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 1)

            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: theme.keycapFill))
                    .overlay {
                        Image(systemName: "terminal.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(nsColor: theme.textSecondary))
                    }
                    .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Terminal")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(nsColor: theme.textPrimary))
                    Text("Utilities")
                        .font(.system(size: 10))
                        .foregroundStyle(Color(nsColor: theme.textSecondary))
                }
                Spacer()
                Text("↵")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color(nsColor: theme.textTertiary))
            }
            .padding(.horizontal, 11)
            .frame(height: 42)
            .background(Color(nsColor: theme.accentSubtle), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .leading) {
                Capsule().fill(Color(nsColor: theme.accent)).frame(width: 3, height: 21).padding(.leading, 3)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)

            Rectangle().fill(Color(nsColor: theme.borderHairline)).frame(height: 1)
            HStack(spacing: 15) {
                previewHint("↑↓", "Navigate", theme: theme)
                previewHint("↵", "Open", theme: theme)
                previewHint("Esc", "Close", theme: theme)
                Spacer(minLength: 0)
                SettingsPulseMark(color: theme.accent).frame(width: 13, height: 13).opacity(0.65)
            }
            .padding(.horizontal, 13)
            .frame(height: 31)
        }
        .background(Color(nsColor: theme.surfaceEffective), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color(nsColor: theme.borderPanel), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Launcher preview: search field, selected Terminal result, and keyboard hints")
    }

    private func previewHint(_ key: String, _ label: String, theme: PanelTheme) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(Color(nsColor: theme.textTertiary))
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Color(nsColor: theme.textSecondary))
        }
    }
}
