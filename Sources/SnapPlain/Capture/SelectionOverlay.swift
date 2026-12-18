import AppKit

/// 一个屏幕一层无边框遮罩窗口，盖住冻结的屏幕画面，等待拖框。
final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class SelectionView: NSView {
    private let shot: ScreenShot
    var onComplete: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?

    private var dragOrigin: CGPoint?
    private var selection: CGRect?
    private var cursorTrackingArea: NSTrackingArea?

    init(shot: ScreenShot) {
        self.shot = shot
        super.init(frame: NSRect(origin: .zero, size: shot.screen.frame.size))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
        window?.invalidateCursorRects(for: self)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let cursorTrackingArea {
            removeTrackingArea(cursorTrackingArea)
        }
        // activeAlways：即使 App 还没抢到 key 窗口，鼠标移进来也立刻显示十字光标
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        cursorTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    override func mouseMoved(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    override func mouseExited(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    // MARK: - 鼠标

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        dragOrigin = point
        selection = CGRect(origin: point, size: .zero)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let origin = dragOrigin else { return }
        let point = convert(event.locationInWindow, from: nil)
        let rect = CGRect(
            x: min(origin.x, point.x),
            y: min(origin.y, point.y),
            width: abs(point.x - origin.x),
            height: abs(point.y - origin.y)
        )
        selection = rect.intersection(bounds)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let rect = selection, rect.width >= 2, rect.height >= 2 else {
            dragOrigin = nil
            selection = nil
            needsDisplay = true
            return
        }
        onComplete?(rect)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onCancel?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    // MARK: - 绘制

    /// 在翻转视图（左上原点）里把 CGImage 正着画出来：
    /// CGContext.draw 默认按 y 向上绘制，翻转视图里直接画会上下颠倒，这里先把 CTM 翻回来。
    private func drawFrozenScreen(clipTo clipRect: CGRect? = nil) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        if let clipRect {
            ctx.clip(to: clipRect)
        }
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(shot.image, in: CGRect(origin: .zero, size: bounds.size))
        ctx.restoreGState()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let boundsRect = bounds

        // 冻结画面
        drawFrozenScreen()

        // 整屏压暗
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.38).cgColor)
        ctx.fill(boundsRect)

        guard let sel = selection, sel.width >= 1, sel.height >= 1 else { return }

        // 选区提亮
        drawFrozenScreen(clipTo: sel)

        // 选区边框
        NSColor.systemBlue.setStroke()
        let border = NSBezierPath(rect: sel.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1
        border.stroke()

        // 像素尺寸角标
        let pixelW = Int((sel.width * shot.pixelScale).rounded())
        let pixelH = Int((sel.height * shot.pixelScale).rounded())
        let text = "\(pixelW) × \(pixelH)" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let textSize = text.size(withAttributes: attrs)
        let pad = NSSize(width: 6, height: 3)
        var labelRect = CGRect(
            x: sel.minX,
            y: sel.minY - textSize.height - pad.height * 2 - 4,
            width: textSize.width + pad.width * 2,
            height: textSize.height + pad.height * 2
        )
        if labelRect.minY < 4 {
            labelRect.origin.y = sel.minY + 4
        }
        if labelRect.maxX > boundsRect.maxX - 4 {
            labelRect.origin.x = boundsRect.maxX - labelRect.width - 4
        }
        let bg = NSBezierPath(roundedRect: labelRect, xRadius: 4, yRadius: 4)
        NSColor.black.withAlphaComponent(0.75).setFill()
        bg.fill()
        text.draw(
            at: CGPoint(x: labelRect.minX + pad.width, y: labelRect.minY + pad.height),
            withAttributes: attrs
        )
    }
}

/// 管理所有屏幕上的遮罩窗口与 Esc 监听。
final class SelectionOverlay {
    private var windows: [OverlayWindow] = []
    private var keyMonitor: Any?
    private let onSelect: (ScreenShot, CGRect) -> Void
    private let onCancel: () -> Void

    init(
        shots: [ScreenShot],
        onSelect: @escaping (ScreenShot, CGRect) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onSelect = onSelect
        self.onCancel = onCancel

        for shot in shots {
            let frame = shot.screen.frame
            let window = OverlayWindow(
                contentRect: frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            // 程序创建的 NSWindow 默认 isReleasedWhenClosed = true，
            // Swift ARC 下 close() 会触发过度释放，闪退在自动释放池回收时。
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            window.acceptsMouseMovedEvents = true
            window.setFrame(frame, display: false)

            let view = SelectionView(shot: shot)
            view.frame = NSRect(origin: .zero, size: frame.size)
            view.onComplete = { [weak self] rect in
                guard let self else { return }
                let callback = self.onSelect
                self.cleanup()
                callback(shot, rect)
            }
            view.onCancel = { [weak self] in
                self?.cancel()
            }
            window.contentView = view

            window.orderFrontRegardless()
            windows.append(window)
        }

        // 任意屏幕按 Esc 都取消（不依赖哪个窗口是 key）
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.cancel()
                return nil
            }
            return event
        }

        // 让其中一个窗口接管键盘焦点
        if let last = windows.last {
            last.makeKey()
        }
    }

    private func cancel() {
        guard keyMonitor != nil || !windows.isEmpty else { return }
        let callback = onCancel
        cleanup()
        callback()
    }

    private func cleanup() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        NSCursor.arrow.set()
    }
}