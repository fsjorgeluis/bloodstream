import Foundation

enum LauncherAppearance: String, Codable, CaseIterable {
    case system, light, dark
}

enum LauncherAccent: String, Codable, CaseIterable {
    case indigo, neutral, system
}

enum LauncherTransparency: String, Codable, CaseIterable {
    case translucent, solid
}

struct LauncherPreferences: Codable, Equatable {
    var schemaVersion = 1
    var hotkeyKeyCode: UInt16 = 49
    var hotkeyModifiers: UInt32 = 0x0800 // Carbon optionKey
    var appearance: LauncherAppearance = .system
    var accent: LauncherAccent = .indigo
    var transparency: LauncherTransparency = .translucent

    static let defaults = LauncherPreferences()

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, hotkeyKeyCode, hotkeyModifiers, appearance, accent, transparency
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? container.decode(Int.self, forKey: .schemaVersion)) ?? 1
        hotkeyKeyCode = (try? container.decode(UInt16.self, forKey: .hotkeyKeyCode)) ?? Self.defaults.hotkeyKeyCode
        hotkeyModifiers = (try? container.decode(UInt32.self, forKey: .hotkeyModifiers)) ?? Self.defaults.hotkeyModifiers
        appearance = (try? container.decode(LauncherAppearance.self, forKey: .appearance)) ?? .system
        accent = (try? container.decode(LauncherAccent.self, forKey: .accent)) ?? .indigo
        transparency = (try? container.decode(LauncherTransparency.self, forKey: .transparency)) ?? .translucent
        if schemaVersion != 1 { self = .defaults }
    }
}

protocol PreferencesFileAccess {
    func read(_ url: URL) throws -> Data
    func writeAtomically(_ data: Data, to url: URL) throws
    func createPrivateDirectory(_ url: URL) throws
}

struct LocalPreferencesFileAccess: PreferencesFileAccess {
    func read(_ url: URL) throws -> Data { try Data(contentsOf: url) }

    func writeAtomically(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    func createPrivateDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    }
}

final class LauncherPreferencesStore {
    let fileURL: URL
    private let fileAccess: PreferencesFileAccess
    private let queue = DispatchQueue(label: "bloodstream.launcher-preferences")

    init(dataDirectory: URL, fileAccess: PreferencesFileAccess = LocalPreferencesFileAccess()) {
        self.fileURL = dataDirectory.appendingPathComponent("launcher-preferences.json")
        self.fileAccess = fileAccess
    }

    static func defaultDataDirectory(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let value = environment[E2EIsolation.dataDirKey], !value.isEmpty {
            return URL(fileURLWithPath: value, isDirectory: true)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Bloodstream", isDirectory: true)
    }

    func load() -> LauncherPreferences {
        queue.sync {
            guard let data = try? fileAccess.read(fileURL),
                  let decoded = try? JSONDecoder().decode(LauncherPreferences.self, from: data) else {
                return .defaults
            }
            return decoded
        }
    }

    func save(_ preferences: LauncherPreferences) throws {
        try queue.sync {
            try fileAccess.createPrivateDirectory(fileURL.deletingLastPathComponent())
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try fileAccess.writeAtomically(encoder.encode(preferences), to: fileURL)
        }
    }
}

enum PreferenceChangeTransaction {
    static func commit(
        previous: LauncherPreferences,
        candidate: LauncherPreferences,
        retryShortcutRegistration: Bool = false,
        prepareShortcut: (LauncherShortcut) -> Bool,
        activate: (LauncherPreferences) -> Bool,
        persist: (LauncherPreferences) throws -> Void
    ) -> Bool {
        if retryShortcutRegistration || previous.hotkeyKeyCode != candidate.hotkeyKeyCode || previous.hotkeyModifiers != candidate.hotkeyModifiers {
            let shortcut = LauncherShortcut(keyCode: candidate.hotkeyKeyCode, modifiers: candidate.hotkeyModifiers)
            guard prepareShortcut(shortcut) else { return false }
        }
        guard activate(candidate) else { return false }
        do {
            try persist(candidate)
            return true
        } catch {
            _ = activate(previous)
            return false
        }
    }
}

extension LauncherAppearance {
    var panelAppearance: PanelAppearance {
        switch self {
        case .system: .system
        case .light: .light
        case .dark: .dark
        }
    }
}

extension LauncherAccent {
    var panelAccent: PanelAccent {
        switch self {
        case .indigo: .indigo
        case .neutral: .neutral
        case .system: .system
        }
    }
}
