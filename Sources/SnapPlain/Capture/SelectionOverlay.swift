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

    private typealias ToolbarAction = BrushToolbar.Action
    private typealias ToolbarItem = BrushToolbar.Item
    private typealias ToolbarLayout = BrushToolbar.Layout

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

    // 取色器状态
    private struct PickFeedback {
        let color: SampledColor
        let hex: String
        let anchor: CGPoint
    }
    private var isPicking = false
    private var pickPoint: CGPoint?
    private var pickFeedback: PickFeedback?
    private var feedbackWorkItem: DispatchWorkItem?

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
        let cursor: NSCursor = (phase == .selecting || (phase == .annotating && isPicking)) ? .crosshair : .arrow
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
        let point = convert(event.locationInWindow, from: nil)
        updateCursor(for: point)
        updatePickPoint(at: point)
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        updateCursor(for: point)
        updateHover(at: point)
        updatePickPoint(at: point)
    }

    override func mouseExited(with event: NSEvent) {
        if hoveredAction != nil {
            hoveredAction = nil
            needsDisplay = true
        }
        if pickPoint != nil {
            pickPoint = nil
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
            } else if isPicking {
                NSCursor.crosshair.set()
            } else if selection?.contains(point) == true {
                NSCursor.crosshair.set()
            } else {
                NSCursor.arrow.set()
            }
        }
    }

    /// 取色模式下记录光标位置（悬停在工具栏上时不显示取色放大镜）。
    private func updatePickPoint(at point: CGPoint) {
        guard phase == .annotating, isPicking else {
            if pickPoint != nil {
                pickPoint = nil
                needsDisplay = true
            }
            return
        }
        let overToolbar = toolbarLayout(forSelection: selection)?.rect.contains(point) ?? false
        let next: CGPoint? = (!overToolbar && bounds.contains(point)) ? point : nil
        if next != pickPoint {
            pickPoint = next
            needsDisplay = true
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
                updateCursor(for: point)
                updateHover(at: point)
                return
            }
            // 取色模式：点哪里就取哪里的颜色（不限于选区），取完自动复制并回到画笔
            if isPicking {
                if bounds.contains(point) {
                    pickColor(at: point)
                }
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
            if isPicking {
                updatePickPoint(at: point)
                return
            }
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
            if isPicking { return }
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
            setPicking(false)
            needsDisplay = true
        case .lineWidth(let index):
            guard BrushPalette.lineWidths.indices.contains(index) else { return }
            selectedWidthIndex = index
            setPicking(false)
            needsDisplay = true
        case .brush:
            setPicking(false)
        case .eyedropper:
            setPicking(!isPicking)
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

    private func setPicking(_ active: Bool) {
        guard isPicking != active else { return }
        isPicking = active
        pickPoint = nil
        if active {
            pickFeedback = nil
            feedbackWorkItem?.cancel()
            feedbackWorkItem = nil
        }
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    /// 取光标处的颜色：复制十六进制色值到剪贴板，退出取色模式并短暂显示「已复制 #XXXXXX」。
    private func pickColor(at point: CGPoint) {
        guard let color = ColorSampler.sample(shot.image, viewPoint: point, pixelScale: shot.pixelScale) else {
            pickPoint = nil
            needsDisplay = true
            return
        }
        let hex = color.hexString
        ClipboardWriter.copyText(hex)

        isPicking = false
        pickPoint = nil
        currentStroke = nil
        pickFeedback = PickFeedback(color: color, hex: hex, anchor: point)
        scheduleFeedbackDismiss()
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    private func scheduleFeedbackDismiss() {
        feedbackWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.pickFeedback = nil
            self?.needsDisplay = true
        }
        feedbackWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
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
        guard let sel else { return nil }
        return BrushToolbar.layout(forSelection: sel, bounds: bounds)
    }

    private var isDarkAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    private func drawToolbar(_ layout: ToolbarLayout, in ctx: CGContext) {
        let state = BrushToolbar.State(
            colorIndex: selectedColorIndex,
            widthIndex: selectedWidthIndex,
            canUndo: !strokes.isEmpty || currentStroke != nil,
            hovered: hoveredAction,
            isDark: isDarkAppearance,
            isPicking: isPicking
        )
        BrushToolbar.draw(layout, state: state, in: ctx)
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
        } else {
            if isPicking, let point = pickPoint {
                drawColorLoupe(at: point, in: ctx)
            }
            if let feedback = pickFeedback {
                drawPickFeedback(feedback, in: ctx)
            }
            if let layout = toolbarLayout(forSelection: sel) {
                drawToolbar(layout, in: ctx)
            }
        }
    }

    // MARK: - 取色放大镜与提示

    /// 取色光标旁的圆形放大镜（最近邻放大 11×11 像素）+ 色块与十六进制色值。
    private func drawColorLoupe(at point: CGPoint, in ctx: CGContext) {
        guard let color = ColorSampler.sample(shot.image, viewPoint: point, pixelScale: shot.pixelScale) else { return }
        let theme = BrushToolbar.Theme(isDark: isDarkAppearance)
        let scale = shot.pixelScale
        let image = shot.image

        // 光标所在像素块中心
        let px = min(max(Int((point.x * scale).rounded(.down)), 0), image.width - 1)
        let py = min(max(Int((point.y * scale).rounded(.down)), 0), image.height - 1)

        let diameter: CGFloat = 84
        let sampleCount = 11
        let cell = diameter / CGFloat(sampleCount)
        let margin: CGFloat = 8

        // 放大镜默认在光标右下方，靠近屏幕边缘时翻到另一侧
        let offset: CGFloat = 16
        var loupeRect = CGRect(x: point.x + offset, y: point.y + offset, width: diameter, height: diameter)
        if loupeRect.maxX > bounds.maxX - margin { loupeRect.origin.x = point.x - offset - diameter }
        if loupeRect.maxY > bounds.maxY - margin { loupeRect.origin.y = point.y - offset - diameter }
        loupeRect.origin.x = min(max(loupeRect.origin.x, margin), max(margin, bounds.maxX - diameter - margin))
        loupeRect.origin.y = min(max(loupeRect.origin.y, margin), max(margin, bounds.maxY - diameter - margin))

        // 圆形底 + 阴影
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 10, color: NSColor.black.withAlphaComponent(0.4).cgColor)
        ctx.setFillColor(theme.panelFill.cgColor)
        ctx.fillEllipse(in: loupeRect)
        ctx.restoreGState()

        // 圆内放大画面
        ctx.saveGState()
        ctx.addEllipse(in: loupeRect)
        ctx.clip()
        let half = sampleCount / 2
        let cropX = max(0, px - half)
        let cropY = max(0, py - half)
        let cropMaxX = min(image.width, px + half + 1)
        let cropMaxY = min(image.height, py + half + 1)
        if cropMaxX > cropX, cropMaxY > cropY,
           let crop = image.cropping(to: CGRect(x: cropX, y: cropY, width: cropMaxX - cropX, height: cropMaxY - cropY)) {
            // 翻转视图里画正立图像：局部坐标翻回 y 向上；最近邻放大保持像素块清晰
            let originX = loupeRect.minX + CGFloat(cropX - (px - half)) * cell
            let originY = loupeRect.minY + CGFloat(cropY - (py - half)) * cell
            let drawW = CGFloat(crop.width) * cell
            let drawH = CGFloat(crop.height) * cell
            ctx.interpolationQuality = .none
            ctx.translateBy(x: originX, y: originY + drawH)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: drawW, height: drawH))
        }
        ctx.restoreGState()

        // 中心像素框（黑白双层描边，深浅背景都看得清）
        let centerCell = CGRect(
            x: loupeRect.midX - cell / 2,
            y: loupeRect.midY - cell / 2,
            width: cell,
            height: cell
        )
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.65).cgColor)
        ctx.setLineWidth(2)
        ctx.stroke(centerCell.insetBy(dx: 0.5, dy: 0.5))
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(1)
        ctx.stroke(centerCell.insetBy(dx: 0.5, dy: 0.5))

        // 圆环描边
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.92).cgColor)
        ctx.setLineWidth(2)
        ctx.strokeEllipse(in: loupeRect.insetBy(dx: 1, dy: 1))
        ctx.setStrokeColor(theme.panelBorder.cgColor)
        ctx.setLineWidth(1)
        ctx.strokeEllipse(in: loupeRect.insetBy(dx: 0.5, dy: 0.5))

        // 色块 + 色值标签条，贴在放大镜下方（放不下翻到上方）
        let chipWidth = badgeWidth(for: color.hexString, fontSize: 13)
        let chipHeight = badgeHeight
        var badgeRect = CGRect(
            x: loupeRect.midX - chipWidth / 2,
            y: loupeRect.maxY + 8,
            width: chipWidth,
            height: chipHeight
        )
        if badgeRect.maxY > bounds.maxY - margin {
            badgeRect.origin.y = loupeRect.minY - 8 - chipHeight
        }
        badgeRect.origin.x = min(max(badgeRect.origin.x, margin), max(margin, bounds.maxX - chipWidth - margin))
        badgeRect.origin.y = min(max(badgeRect.origin.y, margin), max(margin, bounds.maxY - chipHeight - margin))
        drawColorBadge(color: color, text: color.hexString, in: badgeRect, theme: theme, ctx: ctx)
    }

    /// 取色完成后的短暂提示：「已复制 #FFFFFF」。
    private func drawPickFeedback(_ feedback: PickFeedback, in ctx: CGContext) {
        let theme = BrushToolbar.Theme(isDark: isDarkAppearance)
        let text = L10n.t("已复制 \(feedback.hex)", "Copied \(feedback.hex)")
        let width = badgeWidth(for: text, fontSize: 13)
        let height = badgeHeight
        let margin: CGFloat = 8

        var origin = CGPoint(x: feedback.anchor.x + 16, y: feedback.anchor.y + 16)
        if origin.x + width > bounds.maxX - margin { origin.x = feedback.anchor.x - 16 - width }
        if origin.y + height > bounds.maxY - margin { origin.y = feedback.anchor.y - 16 - height }
        origin.x = min(max(origin.x, margin), max(margin, bounds.maxX - width - margin))
        origin.y = min(max(origin.y, margin), max(margin, bounds.maxY - height - margin))

        let badgeRect = CGRect(origin: origin, size: CGSize(width: width, height: height))
        drawColorBadge(color: feedback.color, text: text, in: badgeRect, theme: theme, ctx: ctx)
    }

    private var badgeHeight: CGFloat { 34 }

    private func badgeWidth(for text: String, fontSize: CGFloat) -> CGFloat {
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        return ceil(10 * 2 + 20 + 8 + textWidth)
    }

    private func drawColorBadge(color: SampledColor, text: String, in rect: CGRect, theme: BrushToolbar.Theme, ctx: CGContext) {
        let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: theme.icon]

        // 圆角底 + 阴影 + 细边
        let path = CGPath(roundedRect: rect, cornerWidth: rect.height / 2, cornerHeight: rect.height / 2, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 8, color: NSColor.black.withAlphaComponent(0.3).cgColor)
        ctx.addPath(path)
        ctx.setFillColor(theme.panelFill.cgColor)
        ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(path)
        ctx.setStrokeColor(theme.panelBorder.cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()

        // 色块
        let swatchSize: CGFloat = 20
        let swatchRect = CGRect(
            x: rect.minX + 10,
            y: rect.midY - swatchSize / 2,
            width: swatchSize,
            height: swatchSize
        )
        let swatchPath = CGPath(roundedRect: swatchRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.addPath(swatchPath)
        ctx.setFillColor(
            CGColor(
                srgbRed: CGFloat(color.red) / 255,
                green: CGFloat(color.green) / 255,
                blue: CGFloat(color.blue) / 255,
                alpha: 1
            )
        )
        ctx.fillPath()
        ctx.addPath(swatchPath)
        ctx.setStrokeColor(theme.swatchBorder.cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()

        // 文本
        let textSize = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(
            at: CGPoint(x: swatchRect.maxX + 8, y: rect.midY - textSize.height / 2),
            withAttributes: attrs
        )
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