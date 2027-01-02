import AppKit
import Carbon.HIToolbox
import SwiftUI

struct ShortcutRecorder: NSViewRepresentable {
    let isCapturing: Bool
    let buttonTitle: String
    let onBegin: () -> Void
    let onShortcut: (LauncherShortcut) -> Void
    let onCancel: () -> Void
    let onError: (String) -> Void

    func makeNSView(context: Context) -> ShortcutCaptureView {
        let view = ShortcutCaptureView(frame: NSRect(x: 0, y: 0, width: 84, height: 30))
        view.onShortcut = onShortcut
        view.onCancel = onCancel
        view.onError = onError
        view.onBegin = onBegin
        view.buttonTitle = buttonTitle
        view.setCapturing(isCapturing)
        return view
    }

    func updateNSView(_ view: ShortcutCaptureView, context: Context) {
        view.onShortcut = onShortcut
        view.onCancel = onCancel
        view.onError = onError
        view.onBegin = onBegin
        view.buttonTitle = buttonTitle
        view.setCapturing(isCapturing)
    }
}

final class ShortcutCaptureView: NSView {
    var onShortcut: ((LauncherShortcut) -> Void)?
    var onCancel: (() -> Void)?
    var onError: ((String) -> Void)?
    var onBegin: (() -> Void)?
    var buttonTitle = "Change"
    private(set) var isCapturing = false

    override var acceptsFirstResponder: Bool { true }

    override func accessibilityRole() -> NSAccessibility.Role? { .button }

    override func accessibilityPerformPress() -> Bool {
        if isCapturing { onCancel?() } else { onBegin?() }
        return true
    }

    func setCapturing(_ value: Bool) {
        guard isCapturing != value else {
            setAccessibilityLabel(value ? "Recording shortcut. Press Escape to cancel." : "Change launcher shortcut")
            return
        }
        isCapturing = value
        setAccessibilityLabel(value ? "Recording shortcut. Press Escape to cancel." : "Change launcher shortcut")
        needsDisplay = true
        if value { window?.makeFirstResponder(self) }
    }

    override func draw(_ dirtyRect: NSRect) {
        let bounds = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6)
        (isCapturing ? NSColor.controlAccentColor.withAlphaComponent(0.14) : NSColor.controlBackgroundColor).setFill()
        path.fill()
        NSColor.separatorColor.setStroke()
        path.lineWidth = 1
        path.stroke()
        let label = isCapturing ? "Press keys…" : buttonTitle
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.labelColor
        ]
        let size = (label as NSString).size(withAttributes: attributes)
        (label as NSString).draw(at: NSPoint(x: (bounds.width - size.width) / 2,
                                             y: (bounds.height - size.height) / 2), withAttributes: attributes)
    }

    override func flagsChanged(with event: NSEvent) {
        guard isCapturing else { return }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        onBegin?()
    }

    override func keyDown(with event: NSEvent) {
        guard isCapturing else {
            if event.keyCode == UInt16(kVK_Space) || event.keyCode == UInt16(kVK_Return) {
                onBegin?()
            }
            return
        }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        switch ShortcutCaptureDecision.evaluate(keyCode: event.keyCode, modifiers: modifiers) {
        case .cancel:
            onCancel?()
        case .accepted(let shortcut):
            onShortcut?(shortcut)
        case .rejected(let reason):
            onError?(reason)
        case .keepRecording:
            return
        }
    }
}
