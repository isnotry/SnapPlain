import AppKit

/// 微信截图风格的图标工具栏：白色圆角面板，图标按钮 + 色块 + 粗细 + 撤销/清空/取消/完成。
enum BrushToolbar {
    enum Action: Equatable {
        case brush
        case eyedropper
        case color(Int)
        case lineWidth(Int)
        case undo
        case clear
        case cancel
        case done
    }

    struct Item {
        let action: Action
        let rect: CGRect
    }

    struct Layout {
        let rect: CGRect
        let items: [Item]
        let separators: [CGRect]
    }

    struct State {
        let colorIndex: Int
        let widthIndex: Int
        let canUndo: Bool
        let hovered: Action?
        let isDark: Bool
        /// true 表示当前处于取色器模式（画笔与取色器互斥高亮）
        let isPicking: Bool
    }

    private enum Metrics {
        static let height: CGFloat = 42
        static let padding: CGFloat = 8
        static let buttonHeight: CGFloat = 30
        static let iconButton: CGFloat = 32
        static let swatchHit: CGFloat = 22
        static let widthHit: CGFloat = 24
        static let groupGap: CGFloat = 8
        static let separatorWidth: CGFloat = 1
    }

    /// 与 App 图标同色系的蓝色主题（图标为天蓝 → 靛蓝渐变），按浅色 / 深色外观取不同明度。
    struct Theme {
        let accent: NSColor
        let accentHover: NSColor
        let activeSoftFill: NSColor
        let panelFill: NSColor
        let panelBorder: NSColor
        let separator: NSColor
        let icon: NSColor
        let disabled: NSColor
        let hoverFill: NSColor
        let swatchBorder: NSColor
        let shadow: NSColor

        init(isDark: Bool) {
            if isDark {
                // 深色：面板用深蓝灰，强调色提亮成图标里的天蓝，保证图标与选中态清楚
                accent = NSColor(srgbRed: 0.20, green: 0.47, blue: 0.92, alpha: 1.0)
                accentHover = NSColor(srgbRed: 0.29, green: 0.58, blue: 1.00, alpha: 1.0)
                activeSoftFill = NSColor(srgbRed: 0.29, green: 0.58, blue: 1.00, alpha: 0.24)
                panelFill = NSColor(srgbRed: 0.13, green: 0.14, blue: 0.17, alpha: 0.97)
                panelBorder = NSColor.white.withAlphaComponent(0.14)
                separator = NSColor.white.withAlphaComponent(0.14)
                icon = NSColor(srgbRed: 0.92, green: 0.93, blue: 0.95, alpha: 1.0)
                disabled = NSColor.white.withAlphaComponent(0.26)
                hoverFill = NSColor.white.withAlphaComponent(0.10)
                swatchBorder = NSColor.white.withAlphaComponent(0.24)
                shadow = NSColor.black.withAlphaComponent(0.55)
            } else {
                // 浅色：白色面板 + 图标主蓝
                accent = NSColor(srgbRed: 0.18, green: 0.44, blue: 0.92, alpha: 1.0)
                accentHover = NSColor(srgbRed: 0.12, green: 0.35, blue: 0.82, alpha: 1.0)
                activeSoftFill = NSColor(srgbRed: 0.18, green: 0.44, blue: 0.92, alpha: 0.15)
                panelFill = NSColor(srgbRed: 0.99, green: 0.99, blue: 0.99, alpha: 0.97)
                panelBorder = NSColor.black.withAlphaComponent(0.12)
                separator = NSColor.black.withAlphaComponent(0.12)
                icon = NSColor(srgbRed: 0.20, green: 0.20, blue: 0.22, alpha: 1.0)
                disabled = NSColor.black.withAlphaComponent(0.22)
                hoverFill = NSColor.black.withAlphaComponent(0.06)
                swatchBorder = NSColor.black.withAlphaComponent(0.16)
                shadow = NSColor.black.withAlphaComponent(0.28)
            }
        }
    }

    static func layout(forSelection sel: CGRect, bounds: CGRect) -> Layout? {
        guard bounds.width > 0 else { return nil }

        let height = Metrics.height
        let buttonHeight = Metrics.buttonHeight
        let itemY = (height - buttonHeight) / 2
        let doneTitle = L10n.t("完成", "Done")
        let doneFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let doneTextWidth = ceil((doneTitle as NSString).size(withAttributes: [.font: doneFont]).width)
        let doneWidth = max(60, doneTextWidth + 42)

        var items: [Item] = []
        var separatorXs: [CGFloat] = []
        var x = Metrics.padding

        func appendItem(_ action: Action, width: CGFloat) {
            items.append(Item(action: action, rect: CGRect(x: x, y: itemY, width: width, height: buttonHeight)))
            x += width
        }

        func appendSeparator() {
            x += Metrics.groupGap
            separatorXs.append(x)
            x += Metrics.separatorWidth + Metrics.groupGap
        }

        appendItem(.brush, width: Metrics.iconButton)
        appendItem(.eyedropper, width: Metrics.iconButton)
        appendSeparator()

        for index in BrushPalette.colors.indices {
            appendItem(.color(index), width: Metrics.swatchHit)
        }
        appendSeparator()

        for index in BrushPalette.lineWidths.indices {
            appendItem(.lineWidth(index), width: Metrics.widthHit)
        }
        appendSeparator()

        appendItem(.undo, width: Metrics.iconButton)
        appendItem(.clear, width: Metrics.iconButton)
        appendSeparator()

        appendItem(.cancel, width: Metrics.iconButton)
        x += 4
        appendItem(.done, width: doneWidth)

        let totalWidth = x + Metrics.padding
        let margin: CGFloat = 8
        let gap: CGFloat = 8

        // 微信式贴靠选区：面板右边缘对齐选区右边缘，下方放不下就翻到上方
        var originX = sel.maxX - totalWidth
        originX = min(max(originX, margin), max(margin, bounds.width - totalWidth - margin))
        var originY = sel.maxY + gap
        if originY + height > bounds.height - margin {
            originY = sel.minY - height - gap
        }
        originY = min(max(originY, margin), max(margin, bounds.height - height - margin))

        let toolbarRect = CGRect(x: originX, y: originY, width: totalWidth, height: height)
        let offsetItems = items.map { item in
            Item(action: item.action, rect: item.rect.offsetBy(dx: originX, dy: originY))
        }
        let separators = separatorXs.map { sx in
            CGRect(x: originX + sx, y: originY + (height - 20) / 2, width: Metrics.separatorWidth, height: 20)
        }
        return Layout(rect: toolbarRect, items: offsetItems, separators: separators)
    }

    static func draw(_ layout: Layout, state: State, in ctx: CGContext) {
        let rect = layout.rect
        let theme = Theme(isDark: state.isDark)
        let bgPath = CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil)

        // 面板 + 轻阴影 + 细边（浅色白底 / 深色深蓝灰底）
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 12, color: theme.shadow.cgColor)
        ctx.addPath(bgPath)
        ctx.setFillColor(theme.panelFill.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.addPath(bgPath)
        ctx.setStrokeColor(theme.panelBorder.cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()

        for separator in layout.separators {
            ctx.setFillColor(theme.separator.cgColor)
            ctx.fill(separator)
        }

        let disabledColor = theme.disabled
        let hoverFill = theme.hoverFill

        for item in layout.items {
            switch item.action {
            case .brush, .eyedropper:
                let isEyedropper = item.action == .eyedropper
                let isActive = isEyedropper ? state.isPicking : !state.isPicking
                let bg = CGPath(
                    roundedRect: item.rect.insetBy(dx: 1, dy: 1),
                    cornerWidth: 7,
                    cornerHeight: 7,
                    transform: nil
                )
                if isActive {
                    ctx.addPath(bg)
                    ctx.setFillColor(theme.accent.cgColor)
                    ctx.fillPath()
                } else if state.hovered == item.action {
                    ctx.addPath(bg)
                    ctx.setFillColor(hoverFill.cgColor)
                    ctx.fillPath()
                }
                drawSymbol(
                    named: isEyedropper ? "eyedropper" : "paintbrush.pointed.fill",
                    in: item.rect.insetBy(dx: 8, dy: 7),
                    pointSize: 14,
                    weight: .semibold,
                    color: isActive ? .white : theme.icon
                )

            case .color(let index):
                let center = CGPoint(x: item.rect.midX, y: item.rect.midY)
                let diameter: CGFloat = 14
                let circleRect = CGRect(
                    x: center.x - diameter / 2,
                    y: center.y - diameter / 2,
                    width: diameter,
                    height: diameter
                )
                ctx.setFillColor(BrushPalette.colors[index].cgColor)
                ctx.fillEllipse(in: circleRect)
                ctx.setStrokeColor(theme.swatchBorder.cgColor)
                ctx.setLineWidth(0.75)
                ctx.strokeEllipse(in: circleRect)
                if index == state.colorIndex {
                    let ringRect = circleRect.insetBy(dx: -3, dy: -3)
                    ctx.setStrokeColor(theme.accent.cgColor)
                    ctx.setLineWidth(2)
                    ctx.strokeEllipse(in: ringRect)
                }

            case .lineWidth(let index):
                if index == state.widthIndex {
                    let bg = CGPath(
                        roundedRect: item.rect.insetBy(dx: 1, dy: 1),
                        cornerWidth: 7,
                        cornerHeight: 7,
                        transform: nil
                    )
                    ctx.addPath(bg)
                    ctx.setFillColor(theme.activeSoftFill.cgColor)
                    ctx.fillPath()
                } else if state.hovered == item.action {
                    let bg = CGPath(
                        roundedRect: item.rect.insetBy(dx: 1, dy: 1),
                        cornerWidth: 7,
                        cornerHeight: 7,
                        transform: nil
                    )
                    ctx.addPath(bg)
                    ctx.setFillColor(hoverFill.cgColor)
                    ctx.fillPath()
                }
                let dotDiameters: [CGFloat] = [4, 7, 10]
                let diameter = dotDiameters[min(index, dotDiameters.count - 1)]
                let center = CGPoint(x: item.rect.midX, y: item.rect.midY)
                let dotRect = CGRect(
                    x: center.x - diameter / 2,
                    y: center.y - diameter / 2,
                    width: diameter,
                    height: diameter
                )
                let dotColor = index == state.widthIndex ? theme.accent : theme.icon
                ctx.setFillColor(dotColor.cgColor)
                ctx.fillEllipse(in: dotRect)

            case .undo, .clear, .cancel:
                let symbolName: String
                switch item.action {
                case .undo: symbolName = "arrow.uturn.backward"
                case .clear: symbolName = "trash"
                default: symbolName = "xmark"
                }
                let isDisabled = (item.action == .undo || item.action == .clear) && !state.canUndo
                if !isDisabled && state.hovered == item.action {
                    let bg = CGPath(
                        roundedRect: item.rect.insetBy(dx: 1, dy: 1),
                        cornerWidth: 7,
                        cornerHeight: 7,
                        transform: nil
                    )
                    ctx.addPath(bg)
                    ctx.setFillColor(hoverFill.cgColor)
                    ctx.fillPath()
                }
                drawSymbol(
                    named: symbolName,
                    in: item.rect.insetBy(dx: 8, dy: 8),
                    pointSize: 13,
                    weight: .medium,
                    color: isDisabled ? disabledColor : theme.icon
                )

            case .done:
                let bg = CGPath(
                    roundedRect: item.rect.insetBy(dx: 0, dy: 1),
                    cornerWidth: 7,
                    cornerHeight: 7,
                    transform: nil
                )
                ctx.addPath(bg)
                let hovered = state.hovered == .done
                ctx.setFillColor((hovered ? theme.accentHover : theme.accent).cgColor)
                ctx.fillPath()

                let title = L10n.t("完成", "Done")
                let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
                let textSize = (title as NSString).size(withAttributes: attrs)
                let iconWidth: CGFloat = 12
                let spacing: CGFloat = 4
                let groupWidth = iconWidth + spacing + textSize.width
                let startX = item.rect.midX - groupWidth / 2
                drawSymbol(
                    named: "checkmark",
                    in: CGRect(x: startX, y: item.rect.midY - 7, width: iconWidth, height: 14),
                    pointSize: 12,
                    weight: .bold,
                    color: .white
                )
                (title as NSString).draw(
                    at: CGPoint(x: startX + iconWidth + spacing, y: item.rect.midY - textSize.height / 2),
                    withAttributes: attrs
                )
            }
        }
    }

    private static func drawSymbol(
        named name: String,
        in rect: CGRect,
        pointSize: CGFloat,
        weight: NSFont.Weight,
        color: NSColor
    ) {
        let palette = NSImage.SymbolConfiguration(paletteColors: [color])
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight).applying(palette)
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else {
            return
        }
        let size = image.size
        guard size.width > 0, size.height > 0 else { return }
        let scale = min(rect.width / size.width, rect.height / size.height)
        let drawSize = CGSize(width: size.width * scale, height: size.height * scale)
        let drawRect = CGRect(
            x: rect.midX - drawSize.width / 2,
            y: rect.midY - drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )
        image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}