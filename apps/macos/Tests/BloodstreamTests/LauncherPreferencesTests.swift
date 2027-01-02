import XCTest
@testable import Bloodstream

final class LauncherPreferencesTests: XCTestCase {
    func testDefaultsAreSafeAndVersioned() {
        XCTAssertEqual(LauncherPreferences.defaults, LauncherPreferences())
        XCTAssertEqual(LauncherPreferences.defaults.hotkeyKeyCode, 49)
        XCTAssertEqual(LauncherPreferences.defaults.appearance, .system)
        XCTAssertEqual(LauncherPreferences.defaults.accent, .indigo)
        XCTAssertEqual(LauncherPreferences.defaults.transparency, .translucent)
    }

    func testStoreHonorsBloodstreamDataDirectoryOverride() {
        let override = "/tmp/bloodstream-isolated-data"
        XCTAssertEqual(LauncherPreferencesStore.defaultDataDirectory(environment: [E2EIsolation.dataDirKey: override]).path,
                       URL(fileURLWithPath: override, isDirectory: true).path)
    }

    func testMalformedAndUnknownPreferenceValuesFallBackIndependently() throws {
        let data = Data(#"{"schemaVersion":1,"hotkeyKeyCode":"bad","hotkeyModifiers":8,"appearance":"broken","accent":"neutral","transparency":"solid"}"#.utf8)
        let value = try JSONDecoder().decode(LauncherPreferences.self, from: data)
        XCTAssertEqual(value.hotkeyKeyCode, LauncherPreferences.defaults.hotkeyKeyCode)
        XCTAssertEqual(value.hotkeyModifiers, 8)
        XCTAssertEqual(value.appearance, .system)
        XCTAssertEqual(value.accent, .neutral)
        XCTAssertEqual(value.transparency, .solid)
    }

    func testStorePersistsAtomicPreferencesWithPrivatePermissions() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LauncherPreferencesStore(dataDirectory: root)
        var value = LauncherPreferences.defaults
        value.appearance = .dark
        value.accent = .system
        try store.save(value)
        XCTAssertEqual(store.load(), value)
        let directoryMode = try FileManager.default.attributesOfItem(atPath: root.path)[.posixPermissions] as? NSNumber
        let fileMode = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(directoryMode?.intValue, 0o700)
        XCTAssertEqual(fileMode?.intValue, 0o600)
    }

    func testWriteFailureIsReported() {
        struct FailingAccess: PreferencesFileAccess {
            func read(_ url: URL) throws -> Data { throw CocoaError(.fileReadNoPermission) }
            func writeAtomically(_ data: Data, to url: URL) throws { throw CocoaError(.fileWriteNoPermission) }
            func createPrivateDirectory(_ url: URL) throws {}
        }
        let store = LauncherPreferencesStore(dataDirectory: URL(fileURLWithPath: "/tmp/settings"), fileAccess: FailingAccess())
        XCTAssertThrowsError(try store.save(.defaults))
        XCTAssertEqual(store.load(), .defaults)
    }
}
