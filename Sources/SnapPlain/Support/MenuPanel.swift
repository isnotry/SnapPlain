import AppKit

/// 自定义状态栏菜单面板：用普通窗口代替 NSMenu，这样面板打开时全局热键（截图 / OCR）不会被菜单跟踪循环卡住，
/// 可以顺利冻住包含菜单本身在内的屏幕画面。
final class MenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

enum MenuPanelEntry {
    case item(title: String, shortcut: String?, checked: Bool?, action: () -> Void)
    case separator
}

/// 菜单里的一行：悬停高亮、可显示右侧灰色快捷键与左侧勾选标记。
@MainActor
final class MenuRowView: NSView {
    private let titleLabel: NSTextField
    private let shortcutLabel: NSTextField
    private let checkLabel: NSTextField
    private let onSelect: () -> Void
    private var hovered = false
    private var trackingArea: NSTrackingArea?

    init(title: String, shortcut: String?, checked: Bool?, action: @escaping () -> Void) {
        self.onSelect = action
        titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail

        shortcutLabel = NSTextField(labelWithString: shortcut ?? "")
        shortcutLabel.font = .systemFont(ofSize: 13)
        shortcutLabel.textColor = .secondaryLabelColor
        shortcutLabel.alignment = .right

        checkLabel = NSTextField(labelWithString: checked == true ? "✓" : "")
        checkLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        checkLabel.textColor = .labelColor
        checkLabel.alignment = .center

        super.init(frame: .zero)

        for label in [checkLabel, titleLabel, shortcutLabel] {
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
        }
        checkLabel.setContentHuggingPriority(.required, for: .horizontal)
        shortcutLabel.setContentHuggingPriority(.required, for: .horizontal)
        shortcutLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        NSLayoutConstraint.activate([
            checkLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            checkLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            checkLabel.widthAnchor.constraint(equalToConstant: 14),

            titleLabel.leadingAnchor.constraint(equalTo: checkLabel.trailingAnchor, constant: 4),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: shortcutLabel.leadingAnchor, constant: -8),

            shortcutLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            shortcutLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true)
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(false)
    }

    override func mouseDown(with event: NSEvent) {
        // 和原生菜单一样：按下后松开在同一条目上才触发
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return }
        onSelect()
    }

    private func setHovered(_ value: Bool) {
        guard hovered != value else { return }
        hovered = value
        let color: NSColor = value ? .white : .labelColor
        titleLabel.textColor = color
        checkLabel.textColor = color
        shortcutLabel.textColor = value ? NSColor.white.withAlphaComponent(0.85) : .secondaryLabelColor
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if hovered {
            NSColor.controlAccentColor.setFill()
            let rect = bounds.insetBy(dx: 4, dy: 1)
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
        }
    }
}

/// 分隔线：总高 9pt，线居中。
final class MenuSeparatorView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.setFill()
        NSRect(x: 10, y: bounds.midY, width: max(0, bounds.width - 20), height: 1).fill()
    }
}