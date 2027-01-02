import XCTest
import Carbon.HIToolbox
@testable import Bloodstream

final class HotkeyTests: XCTestCase {
    func testDefaultShortcutAndDisplay() {
        XCTAssertEqual(LauncherShortcut.defaultValue, LauncherShortcut(keyCode: UInt16(kVK_Space), modifiers: UInt32(optionKey)))
        XCTAssertEqual(LauncherShortcut.defaultValue.displayString, "⌥Space")
        XCTAssertEqual(LauncherShortcut.defaultValue.displayComponents, ["⌥", "Space"])
        XCTAssertEqual(LauncherShortcut(keyCode: UInt16(kVK_ANSI_N), modifiers: UInt32(cmdKey | shiftKey)).displayComponents,
                       ["⇧", "⌘", "N"])
    }

    func testRejectsReservedSettingsShortcutBeforeRegistration() {
        XCTAssertEqual(LauncherShortcut.settings.validationMessage, "⌘, is reserved for Settings.")
    }

    func testRequiresSupportedModifierAndKey() {
        XCTAssertNotNil(LauncherShortcut(keyCode: 0, modifiers: 0).validationMessage)
        XCTAssertNotNil(LauncherShortcut(keyCode: 0, modifiers: UInt32(shiftKey)).validationMessage)
        XCTAssertNotNil(LauncherShortcut(keyCode: 128, modifiers: UInt32(cmdKey)).validationMessage)
        XCTAssertNil(LauncherShortcut(keyCode: 0, modifiers: UInt32(cmdKey | shiftKey)).validationMessage)
    }

    func testCaptureAcceptsModifiedKeyRejectsReservedShortcutAndCancelsOnEscape() {
        XCTAssertEqual(ShortcutCaptureDecision.evaluate(keyCode: 0, modifiers: UInt32(cmdKey)),
                       .accepted(LauncherShortcut(keyCode: 0, modifiers: UInt32(cmdKey))))
        XCTAssertEqual(ShortcutCaptureDecision.evaluate(keyCode: UInt16(kVK_ANSI_Comma), modifiers: UInt32(cmdKey)),
                       .rejected("⌘, is reserved for Settings."))
        XCTAssertEqual(ShortcutCaptureDecision.evaluate(keyCode: UInt16(kVK_Escape), modifiers: 0), .cancel)
        XCTAssertEqual(ShortcutCaptureDecision.evaluate(keyCode: 0, modifiers: 0),
                       .rejected("Hold Command, Option, or Control with the key."))
    }

    func testStaleHotkeyEventsAreIgnoredAfterReassignment() {
        var gate = HotkeyEventGate()
        gate.activate(4)
        XCTAssertTrue(gate.accepts(4))
        gate.activate(5)
        XCTAssertFalse(gate.accepts(4))
        XCTAssertTrue(gate.accepts(5))
        gate.clear()
        XCTAssertFalse(gate.accepts(5))
    }

    func testPreferenceChangeRollsBackActiveBindingWhenPersistenceFails() {
        var active = LauncherPreferences.defaults
        var activationLog: [LauncherPreferences] = []
        var candidate = active
        candidate.hotkeyKeyCode = 0
        candidate.hotkeyModifiers = UInt32(cmdKey)

        let committed = PreferenceChangeTransaction.commit(
            previous: active,
            candidate: candidate,
            prepareShortcut: { _ in true },
            activate: { value in
                activationLog.append(value)
                active = value
                return true
            },
            persist: { _ in throw CocoaError(.fileWriteNoPermission) }
        )

        XCTAssertFalse(committed)
        XCTAssertEqual(activationLog, [candidate, .defaults])
        XCTAssertEqual(active, .defaults)
    }

    func testAccentChangeSkipsUnavailableShortcut() {
        var candidate = LauncherPreferences.defaults
        candidate.accent = .neutral
        var saved: LauncherPreferences?
        XCTAssertTrue(PreferenceChangeTransaction.commit(
            previous: .defaults,
            candidate: candidate,
            prepareShortcut: { _ in XCTFail("Unexpected registration attempt"); return false },
            activate: { $0 == candidate },
            persist: { saved = $0 }
        ))
        XCTAssertEqual(saved, candidate)
    }

    func testExplicitShortcutRetryRegistersUnchangedShortcut() {
        var prepared: LauncherShortcut?
        XCTAssertTrue(PreferenceChangeTransaction.commit(
            previous: .defaults,
            candidate: .defaults,
            retryShortcutRegistration: true,
            prepareShortcut: { prepared = $0; return true },
            activate: { $0 == .defaults },
            persist: { _ in }
        ))
        XCTAssertEqual(prepared, LauncherShortcut(keyCode: LauncherPreferences.defaults.hotkeyKeyCode,
                                                  modifiers: LauncherPreferences.defaults.hotkeyModifiers))
    }

    func testPreferenceChangeDoesNotPersistWhenRegistrationFails() {
        var didPersist = false
        var candidate = LauncherPreferences.defaults
        candidate.hotkeyKeyCode = 0
        candidate.hotkeyModifiers = UInt32(cmdKey)
        let committed = PreferenceChangeTransaction.commit(
            previous: .defaults,
            candidate: candidate,
            prepareShortcut: { _ in false },
            activate: { _ in true },
            persist: { _ in didPersist = true }
        )
        XCTAssertFalse(committed)
        XCTAssertFalse(didPersist)
    }
}
