import AppKit
import Carbon.HIToolbox

struct LauncherShortcut: Equatable {
    let keyCode: UInt16
    let modifiers: UInt32

    static let defaultValue = LauncherShortcut(keyCode: UInt16(kVK_Space), modifiers: UInt32(optionKey))
    static let settings = LauncherShortcut(keyCode: UInt16(kVK_ANSI_Comma), modifiers: UInt32(cmdKey))
    static let requiredModifiers = UInt32(cmdKey | optionKey | controlKey)
    static let permittedModifiers = requiredModifiers | UInt32(shiftKey)

    var validationMessage: String? {
        guard keyCode <= 127 else { return "Choose a supported key." }
        guard modifiers & Self.requiredModifiers != 0 else { return "Hold Command, Option, or Control with the key." }
        guard modifiers & ~Self.permittedModifiers == 0 else { return "That modifier combination is not supported." }
        if self == Self.settings { return "⌘, is reserved for Settings." }
        return nil
    }

    var displayString: String {
        displayComponents.joined()
    }

    var displayComponents: [String] {
        var result: [String] = []
        if modifiers & UInt32(controlKey) != 0 { result.append("⌃") }
        if modifiers & UInt32(optionKey) != 0 { result.append("⌥") }
        if modifiers & UInt32(shiftKey) != 0 { result.append("⇧") }
        if modifiers & UInt32(cmdKey) != 0 { result.append("⌘") }
        if keyCode == UInt16(kVK_Space) { result.append("Space"); return result }
        if keyCode == UInt16(kVK_ANSI_Comma) { result.append(","); return result }
        let labels: [UInt16: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
            11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 31: "O", 32: "U",
            34: "I", 35: "P", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M"
        ]
        result.append(labels[keyCode] ?? "Key \(keyCode)")
        return result
    }
}

enum ShortcutCaptureDecision: Equatable {
    case keepRecording
    case cancel
    case accepted(LauncherShortcut)
    case rejected(String)

    static func evaluate(keyCode: UInt16, modifiers: UInt32) -> ShortcutCaptureDecision {
        if keyCode == UInt16(kVK_Escape) { return .cancel }
        let candidate = LauncherShortcut(keyCode: keyCode, modifiers: modifiers)
        if let message = candidate.validationMessage { return .rejected(message) }
        return .accepted(candidate)
    }
}

struct HotkeyEventGate {
    private(set) var activeID: UInt32 = 0
    mutating func activate(_ id: UInt32) { activeID = id }
    mutating func clear() { activeID = 0 }
    func accepts(_ id: UInt32) -> Bool { id != 0 && id == activeID }
}

final class HotkeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var pendingHotKeyRef: EventHotKeyRef?
    private var pendingID: UInt32 = 0
    private var pendingShortcut: LauncherShortcut?
    private var handlerRef: EventHandlerRef?
    private var activeID: UInt32 = 0
    private var eventGate = HotkeyEventGate()
    private var nextID: UInt32 = 1
    private var isCapturing = false
    private(set) var shortcut: LauncherShortcut?
    var onHotkey: ((UInt64) -> Void)?

    func setCapturing(_ value: Bool) { isCapturing = value }

    deinit { unregister() }

    func register(shortcut: LauncherShortcut = .defaultValue) -> Bool {
        if self.shortcut != nil { return reconfigure(to: shortcut) }
        guard shortcut.validationMessage == nil, installHandler() else { return false }
        guard let candidate = registerCandidate(shortcut) else {
            removeHandler()
            return false
        }
        hotKeyRef = candidate.ref
        activeID = candidate.id
        eventGate.activate(candidate.id)
        self.shortcut = shortcut
        return true
    }

    /// Registers the candidate before releasing the current shortcut. A failed candidate leaves
    /// the old Carbon registration untouched.
    func reconfigure(to candidateShortcut: LauncherShortcut) -> Bool {
        guard prepareReconfigure(to: candidateShortcut) else { return false }
        return commitReconfigure()
    }

    func prepareReconfigure(to candidateShortcut: LauncherShortcut) -> Bool {
        guard candidateShortcut.validationMessage == nil else { return false }
        guard let oldShortcut = shortcut else { return register(shortcut: candidateShortcut) }
        if candidateShortcut == oldShortcut {
            cancelReconfigure()
            return true
        }
        cancelReconfigure()
        guard let candidate = registerCandidate(candidateShortcut) else { return false }
        pendingHotKeyRef = candidate.ref
        pendingID = candidate.id
        pendingShortcut = candidateShortcut
        return true
    }

    @discardableResult
    func commitReconfigure() -> Bool {
        guard let pendingHotKeyRef, let pendingShortcut else { return true }
        let oldRef = hotKeyRef
        hotKeyRef = pendingHotKeyRef
        activeID = pendingID
        eventGate.activate(pendingID)
        shortcut = pendingShortcut
        self.pendingHotKeyRef = nil
        self.pendingID = 0
        self.pendingShortcut = nil
        if let oldRef { UnregisterEventHotKey(oldRef) }
        return true
    }

    func cancelReconfigure() {
        if let pendingHotKeyRef { UnregisterEventHotKey(pendingHotKeyRef) }
        pendingHotKeyRef = nil
        pendingID = 0
        pendingShortcut = nil
    }

    func unregister() {
        cancelReconfigure()
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
        shortcut = nil
        activeID = 0
        eventGate.clear()
        removeHandler()
    }

    private func registerCandidate(_ shortcut: LauncherShortcut) -> (ref: EventHotKeyRef, id: UInt32)? {
        let identifier = nextID
        nextID &+= 1
        let hotKeyID = EventHotKeyID(signature: OSType(0x4253484B), id: identifier)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.modifiers, hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return nil }
        return (ref, identifier)
    }

    private func installHandler() -> Bool {
        guard handlerRef == nil else { return true }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let userData, let event else { return noErr }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            var identifier = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier) == noErr,
                  manager.eventGate.accepts(identifier.id), !manager.isCapturing else { return noErr }
            let activeID = identifier.id
            let timestamp = DispatchTime.now().uptimeNanoseconds
            DispatchQueue.main.async {
                guard manager.activeID == activeID else { return }
                manager.onHotkey?(timestamp)
            }
            return noErr
        }, 1, &eventType, userData, &handlerRef)
        return status == noErr
    }

    private func removeHandler() {
        if let handlerRef { RemoveEventHandler(handlerRef) }
        handlerRef = nil
    }
}
