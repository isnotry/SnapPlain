import AppKit
import Carbon.HIToolbox

/// 点一下进入录制状态，按下一组带修饰键的组合即可保存；Esc 取消。
@MainActor
final class HotKeyRecorderView: NSView {
    var combo: HotKeyCombo
    var onCommit: ((HotKeyCombo) -> Void)?

    private var isRecording = false
    private var liveModifiers: NSEvent.ModifierFlags = []

    init(combo: HotKeyCombo) {
        self.combo = combo
        super.init(frame: NSRect(x: 0, y: 0, width: 150, height: 26))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 150, height: 26) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        beginRecording()
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            if event.keyCode == UInt16(kVK_Space) || event.keyCode == UInt16(kVK_Return) {
                beginRecording()
            } else {
                super.keyDown(with: event)
            }
            return
        }

        if event.keyCode == UInt16(kVK_Escape) {
            endRecording()
            return
        }

        let modifiers = HotKeyCombo.carbonModifiers(from: event.modifierFlags)
        let newCombo = HotKeyCombo(keyCode: UInt32(event.keyCode), modifiers: modifiers)
        // 必须带 ⌃ / ⌥ / ⌘ 之一，避免把普通打字变成全局热键
        guard newCombo.hasStrongModifier else {
            NSSound.beep()
            return
        }
        combo = newCombo
        endRecording()
        onCommit?(newCombo)
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else { return }
        liveModifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        needsDisplay = true
    }

    override func resignFirstResponder() -> Bool {
        if isRecording { endRecording() }
        return true
    }

    private func beginRecording() {
        isRecording = true
        liveModifiers = []
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    private func endRecording() {
        isRecording = false
        liveModifiers = []
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)

        if isRecording {
            NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
            path.fill()
            NSColor.controlAccentColor.setStroke()
            path.lineWidth = 1.5
        } else {
            NSColor.controlBackgroundColor.setFill()
            path.fill()
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1
        }
        path.stroke()

        let text: String
        if isRecording {
            let symbols = HotKeyCombo.modifierSymbols(from: liveModifiers)
            text = symbols.isEmpty ? L10n.t("按下新快捷键…", "Press keys…") : symbols + "…"
        } else {
            text = combo.displayString
        }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: isRecording ? .medium : .regular),
            .foregroundColor: isRecording ? NSColor.controlAccentColor : NSColor.labelColor
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let origin = CGPoint(
            x: max(4, bounds.midX - size.width / 2),
            y: bounds.midY - size.height / 2
        )
        (text as NSString).draw(at: origin, withAttributes: attrs)
    }
}