import AppKit

/// 屏幕底部 / 选区附近一闪而过的轻提示条，不抢焦点。
enum Toast {
    private static var currentPanel: NSPanel?
    private static var dismissWorkItem: DispatchWorkItem?

    @MainActor
    static func show(_ text: String, near rect: CGRect? = nil) {
        dismissWorkItem?.cancel()
        currentPanel?.orderOut(nil)

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        label.sizeToFit()

        let padding = NSSize(width: 18, height: 10)
        let size = NSSize(
            width: ceil(label.frame.width) + padding.width * 2,
            height: ceil(label.frame.height) + padding.height * 2
        )

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary, .ignoresCycle]

        let container = NSView(frame: NSRect(origin: .zero, size: size))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor
        container.layer?.cornerRadius = size.height / 2
        label.frame = NSRect(x: padding.width, y: padding.height, width: label.frame.width, height: label.frame.height)
        container.addSubview(label)
        panel.contentView = container

        // 定位：有选区就贴在选区下方，否则主屏底部居中
        var origin = CGPoint.zero
        if let rect,
           let screen = NSScreen.screens.first(where: { $0.frame.intersects(rect) }) ?? NSScreen.main {
            let visible = screen.visibleFrame
            origin = CGPoint(x: rect.midX - size.width / 2, y: rect.minY - size.height - 12)
            if origin.y < visible.minY { origin.y = rect.maxY + 12 }
            origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        } else if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            origin = CGPoint(x: visible.midX - size.width / 2, y: visible.minY + 80)
        }
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        currentPanel = panel

        let panelToClose = panel
        let work = DispatchWorkItem {
            panelToClose.orderOut(nil)
            if currentPanel === panelToClose { currentPanel = nil }
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
    }
}