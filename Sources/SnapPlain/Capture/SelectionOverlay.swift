import AppKit
import SnapPlainCore

/// 一个屏幕一层无边框遮罩窗口，盖住冻结的屏幕画面，等待拖框。
final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class SelectionView: NSView {
    private enum Phase {
        case selecting
        case annotating
    }

    private enum ToolbarAction: Equatable {
        case color(Int)
        case lineWidth(Int)
        case undo
        case clear
        case cancel
        case done
    }

    private struct ToolbarItem {
        let action: ToolbarAction
        let rect: CGRect
    }

    private struct ToolbarLayout {
        let rect: CGRect
        let items: [ToolbarItem]
        let separators: [CGRect]
    }

    private let shot: ScreenShot
    private let allowsAnnotation: Bool
    var onComplete: ((CGRect, [AnnotationStroke]) -> Void)?
    var onCancel: (() -> Void)?

    private var phase: Phase = .selecting
    private var dragOrigin: CGPoint?
    private var selection: CGRect?
    private var cursorTrackingArea: NSTrackingArea?

    // 画笔标注状态
    private var strokes: [AnnotationStroke] = []
    private var currentStroke: AnnotationStroke?
    private var selectedColorIndex = BrushPalette.defaultColorIndex
    private var selectedWidthIndex = BrushPalette.defaultWidthIndex
    private var hoveredAction: ToolbarAction?
    private var didComplete = false

    init(shot: ScreenShot, allowsAnnotation: Bool) {
        self.shot = shot
        self.allowsAnnotation = allowsAnnotation
        super.init(frame: NSRect(origin: .zero, size: shot.screen.frame.size))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        let cursor: NSCursor = phase == .selecting ? .crosshair : .arrow
        addCursorRect(bounds, cursor: cursor)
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
        updateCursor(for: convert(event.locationInWindow, from: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        updateCursor(for: point)
        updateHover(at: point)
    }

    override func mouseExited(with event: NSEvent) {
        if hoveredAction != nil {
            hoveredAction = nil
            needsDisplay = true
        }
        NSCursor.arrow.set()
    }

    private func updateCursor(for point: CGPoint) {
        switch phase {
        case .selecting:
            NSCursor.crosshair.set()
        case .annotating:
            if let layout = toolbarLayout(forSelection: selection), layout.rect.contains(point) {
                NSCursor.arrow.set()
            } else if selection?.contains(point) == true {
                NSCursor.crosshair.set()
            } else {
                NSCursor.arrow.set()
            }
        }
    }

    private func updateHover(at point: CGPoint) {
        guard phase == .annotating, let layout = toolbarLayout(forSelection: selection) else {
            if hoveredAction != nil {
                hoveredAction = nil
                needsDisplay = true
            }
            return
        }
        let hover = layout.items.first(where: { $0.rect.contains(point) })?.action
        if hover != hoveredAction {
            hoveredAction = hover
            needsDisplay = true
        }
    }

    // MARK: - 鼠标

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)

        switch phase {
        case .selecting:
            dragOrigin = point
            selection = CGRect(origin: point, size: .zero)
            needsDisplay = true

        case .annotating:
            // 先判断是否点在工具栏上
            if let layout = toolbarLayout(forSelection: selection),
               let item = layout.items.first(where: { $0.rect.contains(point) }) {
                perform(item.action)
                return
            }
            guard let sel = selection, sel.contains(point) else { return }
            currentStroke = AnnotationStroke(
                points: [clamp(point, to: sel)],
                color: BrushPalette.colors[selectedColorIndex],
                lineWidth: BrushPalette.lineWidths[selectedWidthIndex]
            )
            needsDisplay = true
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        switch phase {
        case .selecting:
            guard let origin = dragOrigin else { return }
            let rect = CGRect(
                x: min(origin.x, point.x),
                y: min(origin.y, point.y),
                width: abs(point.x - origin.x),
                height: abs(point.y - origin.y)
            )
            selection = rect.intersection(bounds)
            needsDisplay = true

        case .annotating:
            guard let sel = selection, var stroke = currentStroke else { return }
            let clamped = clamp(point, to: sel)
            if let last = stroke.points.last {
                let dx = clamped.x - last.x
                let dy = clamped.y - last.y
                if dx * dx + dy * dy < 0.25 { return }
            }
            stroke.points.append(clamped)
            currentStroke = stroke
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        switch phase {
        case .selecting:
            guard let rect = selection, rect.width >= 2, rect.height >= 2 else {
                dragOrigin = nil
                selection = nil
                needsDisplay = true
                return
            }
            dragOrigin = nil
            if allowsAnnotation {
                phase = .annotating
                snapSelectionIfNeeded()
                window?.makeFirstResponder(self)
                window?.invalidateCursorRects(for: self)
                NSCursor.crosshair.set()
                needsDisplay = true
            } else {
                complete(with: rect, strokes: [])
            }

        case .annotating:
            guard var stroke = currentStroke, let sel = selection else { return }
            let clamped = clamp(point, to: sel)
            if stroke.points.last != clamped {
                stroke.points.append(clamped)
            }
            strokes.append(stroke)
            currentStroke = nil
            needsDisplay = true
        }
    }

    private func clamp(_ point: CGPoint, to rect: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(point.x, rect.minX), rect.maxX),
            y: min(max(point.y, rect.minY), rect.maxY)
        )
    }

    private func snapSelectionIfNeeded() {
        guard let sel = selection else { return }
        selection = CGRect(
            x: sel.minX.rounded(),
            y: sel.minY.rounded(),
            width: sel.width.rounded(),
            height: sel.height.rounded()
        ).intersection(bounds)
    }

    // MARK: - 键盘

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onCancel?()
            return
        }

        guard phase == .annotating else {
            super.keyDown(with: event)
            return
        }

        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased()

        if mods.isEmpty, event.keyCode == 36 || event.keyCode == 76 { // Return / Enter
            finishAnnotation()
            return
        }
        if mods == .command, key == "c" {
            finishAnnotation()
            return
        }
        if mods == .command, key == "z" {
            undoLastStroke()
            return
        }
        if mods.isEmpty, event.keyCode == 51 || event.keyCode == 117 { // Delete / Forward Delete
            undoLastStroke()
            return
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    // MARK: - 标注动作

    private func perform(_ action: ToolbarAction) {
        switch action {
        case .color(let index):
            guard BrushPalette.colors.indices.contains(index) else { return }
            selectedColorIndex = index
            needsDisplay = true
        case .lineWidth(let index):
            guard BrushPalette.lineWidths.indices.contains(index) else { return }
            selectedWidthIndex = index
            needsDisplay = true
        case .undo:
            undoLastStroke()
        case .clear:
            strokes.removeAll()
            currentStroke = nil
            needsDisplay = true
        case .cancel:
            onCancel?()
        case .done:
            finishAnnotation()
        }
    }

    private func undoLastStroke() {
        guard !strokes.isEmpty else { return }
        strokes.removeLast()
        needsDisplay = true
    }

    private func finishAnnotation() {
        guard phase == .annotating, let rect = selection else { return }
        complete(with: rect, strokes: strokes)
    }

    private func complete(with rect: CGRect, strokes: [AnnotationStroke]) {
        guard !didComplete else { return }
        didComplete = true
        onComplete?(rect, strokes)
    }

    // MARK: - 工具栏布局与绘制

    private func toolbarLayout(forSelection sel: CGRect?) -> ToolbarLayout? {
        guard let sel, bounds.width > 0 else { return nil }

        let height: CGFloat = 40
        let padding: CGFloat = 10
        let swatchHit: CGFloat = 24
        let widthHit: CGFloat = 26
        let buttonHeight: CGFloat = 28
        let buttonSpacing: CGFloat = 4
        let groupGap: CGFloat = 8
        let separatorWidth: CGFloat = 1

        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let textActions: [(ToolbarAction, String)] = [
            (.undo, L10n.t("撤销", "Undo")),
            (.clear, L10n.t("清空", "Clear")),
            (.cancel, L10n.t("取消", "Cancel")),
            (.done, L10n.t("完成", "Done"))
        ]

        var items: [ToolbarItem] = []
        var separatorXs: [CGFloat] = []
        var x = padding

        for index in BrushPalette.colors.indices {
            items.append(ToolbarItem(
                action: .color(index),
                rect: CGRect(x: x, y: (height - buttonHeight) / 2, width: swatchHit, height: buttonHeight)
            ))
            x += swatchHit
        }

        x += groupGap
        separatorXs.append(x)
        x += separatorWidth + groupGap

        for index in BrushPalette.lineWidths.indices {
            items.append(ToolbarItem(
                action: .lineWidth(index),
                rect: CGRect(x: x, y: (height - buttonHeight) / 2, width: widthHit, height: buttonHeight)
            ))
            x += widthHit
        }

        x += groupGap
        separatorXs.append(x)
        x += separatorWidth + groupGap

        for (index, pair) in textActions.enumerated() {
            let textWidth = ceil((pair.1 as NSString).size(withAttributes: attrs).width) + 18
            items.append(ToolbarItem(
                action: pair.0,
                rect: CGRect(x: x, y: (height - buttonHeight) / 2, width: textWidth, height: buttonHeight)
            ))
            x += textWidth
            if index < textActions.count - 1 {
                x += buttonSpacing
            }
        }

        let totalWidth = x + padding
        let margin: CGFloat = 8
        let gap: CGFloat = 10

        var originX = sel.midX - totalWidth / 2
        originX = min(max(originX, margin), max(margin, bounds.width - totalWidth - margin))
        var originY = sel.maxY + gap
        if originY + height > bounds.height - margin {
            originY = sel.minY - height - gap
        }
        originY = min(max(originY, margin), max(margin, bounds.height - height - margin))

        let toolbarRect = CGRect(x: originX, y: originY, width: totalWidth, height: height)
        let offsetItems = items.map { item in
            ToolbarItem(action: item.action, rect: item.rect.offsetBy(dx: originX, dy: originY))
        }
        let separators = separatorXs.map { sx in
            CGRect(x: originX + sx, y: originY + 10, width: separatorWidth, height: height - 20)
        }
        return ToolbarLayout(rect: toolbarRect, items: offsetItems, separators: separators)
    }

    private func drawToolbar(_ layout: ToolbarLayout, in ctx: CGContext) {
        let rect = layout.rect
        let bgPath = CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 10, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.addPath(bgPath)
        ctx.setFillColor(NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 0.94).cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.addPath(bgPath)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()

        for separator in layout.separators {
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.18).cgColor)
            ctx.fill(separator)
        }

        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let boldFont = NSFont.systemFont(ofSize: 12, weight: .semibold)

        for item in layout.items {
            switch item.action {
            case .color(let index):
                let center = CGPoint(x: item.rect.midX, y: item.rect.midY)
                let diameter: CGFloat = 16
                let circleRect = CGRect(
                    x: center.x - diameter / 2,
                    y: center.y - diameter / 2,
                    width: diameter,
                    height: diameter
                )
                ctx.setFillColor(BrushPalette.colors[index].cgColor)
                ctx.fillEllipse(in: circleRect)
                // 细描边让黑/白色块在深色工具栏上也看得清
                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.28).cgColor)
                ctx.setLineWidth(1)
                ctx.strokeEllipse(in: circleRect)
                if index == selectedColorIndex {
                    let ringRect = circleRect.insetBy(dx: -3, dy: -3)
                    ctx.setStrokeColor(NSColor.white.cgColor)
                    ctx.setLineWidth(2)
                    ctx.strokeEllipse(in: ringRect)
                }

            case .lineWidth(let index):
                if index == selectedWidthIndex {
                    let bg = CGPath(
                        roundedRect: item.rect.insetBy(dx: 2, dy: 2),
                        cornerWidth: 6,
                        cornerHeight: 6,
                        transform: nil
                    )
                    ctx.addPath(bg)
                    ctx.setFillColor(NSColor(srgbRed: 0.04, green: 0.52, blue: 1.0, alpha: 0.9).cgColor)
                    ctx.fillPath()
                }
                let dotDiameters: [CGFloat] = [4, 7, 11]
                let diameter = dotDiameters[min(index, dotDiameters.count - 1)]
                let center = CGPoint(x: item.rect.midX, y: item.rect.midY)
                let dotRect = CGRect(
                    x: center.x - diameter / 2,
                    y: center.y - diameter / 2,
                    width: diameter,
                    height: diameter
                )
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fillEllipse(in: dotRect)

            case .undo, .clear, .cancel, .done:
                let title: String
                let isDone: Bool
                switch item.action {
                case .undo:
                    title = L10n.t("撤销", "Undo")
                    isDone = false
                case .clear:
                    title = L10n.t("清空", "Clear")
                    isDone = false
                case .cancel:
                    title = L10n.t("取消", "Cancel")
                    isDone = false
                default:
                    title = L10n.t("完成", "Done")
                    isDone = true
                }

                let isDisabled = (item.action == .undo || item.action == .clear) && strokes.isEmpty && currentStroke == nil
                if isDone {
                    let bg = CGPath(
                        roundedRect: item.rect.insetBy(dx: 1, dy: 1),
                        cornerWidth: 6,
                        cornerHeight: 6,
                        transform: nil
                    )
                    ctx.addPath(bg)
                    ctx.setFillColor(NSColor(srgbRed: 0.04, green: 0.52, blue: 1.0, alpha: 1.0).cgColor)
                    ctx.fillPath()
                } else if hoveredAction == item.action && !isDisabled {
                    let bg = CGPath(
                        roundedRect: item.rect.insetBy(dx: 1, dy: 1),
                        cornerWidth: 6,
                        cornerHeight: 6,
                        transform: nil
                    )
                    ctx.addPath(bg)
                    ctx.setFillColor(NSColor.white.withAlphaComponent(0.12).cgColor)
                    ctx.fillPath()
                }

                let textFont = isDone ? boldFont : font
                let color = NSColor.white.withAlphaComponent(isDisabled ? 0.35 : 1.0)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: textFont,
                    .foregroundColor: color
                ]
                let textSize = (title as NSString).size(withAttributes: attrs)
                let textOrigin = CGPoint(
                    x: item.rect.midX - textSize.width / 2,
                    y: item.rect.midY - textSize.height / 2
                )
                (title as NSString).draw(at: textOrigin, withAttributes: attrs)
            }
        }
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

        // 画笔笔迹（裁剪在选区内）
        let allStrokes = strokes + (currentStroke.map { [$0] } ?? [])
        if !allStrokes.isEmpty {
            ctx.saveGState()
            ctx.clip(to: sel)
            AnnotationRenderer.draw(allStrokes, in: ctx)
            ctx.restoreGState()
        }

        // 选区边框
        NSColor.systemBlue.setStroke()
        let border = NSBezierPath(rect: sel.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1
        border.stroke()

        if phase == .selecting {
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
        } else if let layout = toolbarLayout(forSelection: sel) {
            drawToolbar(layout, in: ctx)
        }
    }
}

/// 管理所有屏幕上的遮罩窗口与 Esc 监听。
final class SelectionOverlay {
    private var windows: [OverlayWindow] = []
    private var keyMonitor: Any?
    private let onSelect: (ScreenShot, CGRect, [AnnotationStroke]) -> Void
    private let onCancel: () -> Void

    init(
        shots: [ScreenShot],
        allowsAnnotation: Bool,
        onSelect: @escaping (ScreenShot, CGRect, [AnnotationStroke]) -> Void,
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

            let view = SelectionView(shot: shot, allowsAnnotation: allowsAnnotation)
            view.frame = NSRect(origin: .zero, size: frame.size)
            view.onComplete = { [weak self] rect, strokes in
                guard let self else { return }
                let callback = self.onSelect
                self.cleanup()
                callback(shot, rect, strokes)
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
            if let view = last.contentView {
                last.makeFirstResponder(view)
            }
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