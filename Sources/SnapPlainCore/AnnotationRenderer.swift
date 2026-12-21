import CoreGraphics

/// 与界面框架无关的 RGBA 颜色，方便核心渲染逻辑复用与单测。
public struct AnnotationColor: Equatable, Sendable {
    public let red: CGFloat
    public let green: CGFloat
    public let blue: CGFloat
    public let alpha: CGFloat

    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

/// 一笔自由手绘：顶点使用视图坐标（左上原点、单位为点）。
public struct AnnotationStroke: Sendable {
    public var points: [CGPoint]
    public var color: AnnotationColor
    public var lineWidth: CGFloat

    public init(points: [CGPoint], color: AnnotationColor, lineWidth: CGFloat) {
        self.points = points
        self.color = color
        self.lineWidth = lineWidth
    }
}

/// 画笔笔迹的路径生成与合成渲染（纯 CoreGraphics，无第三方依赖）。
public enum AnnotationRenderer {
    /// 生成一笔平滑曲线：相邻点之间用二次贝塞尔、取中点作为衔接，避免折线棱角。
    public static func path(for points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)

        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }
        if points.count > 2 {
            for index in 1..<(points.count - 1) {
                let current = points[index]
                let next = points[index + 1]
                let mid = CGPoint(x: (current.x + next.x) / 2, y: (current.y + next.y) / 2)
                path.addQuadCurve(to: mid, control: current)
            }
            if let last = points.last {
                path.addLine(to: last)
            }
        }
        return path
    }

    /// 在当前 CGContext 坐标系里绘制所有笔画（坐标与线宽使用当前用户空间单位）。
    public static func draw(_ strokes: [AnnotationStroke], in context: CGContext) {
        context.saveGState()
        context.setLineCap(.round)
        context.setLineJoin(.round)

        for stroke in strokes {
            guard let first = stroke.points.first else { continue }
            let width = max(stroke.lineWidth, 0.5)
            context.setStrokeColor(stroke.color.cgColor)
            context.setFillColor(stroke.color.cgColor)

            if stroke.points.count == 1 {
                // 单击只落一个圆点
                let radius = width / 2
                context.fillEllipse(in: CGRect(x: first.x - radius, y: first.y - radius, width: radius * 2, height: radius * 2))
                continue
            }

            context.setLineWidth(width)
            context.addPath(path(for: stroke.points))
            context.strokePath()
        }
        context.restoreGState()
    }

    /// 把视图坐标（相对 `cropOrigin`、左上原点）里的笔画合成到已裁剪的像素图上。
    /// - Parameters:
    ///   - cropped: 已裁剪的截图像素图
    ///   - cropOrigin: 裁剪区在屏幕视图坐标里的左上角原点
    ///   - pixelScale: 像素 / 点（Retina 为 2）
    public static func flatten(
        cropped: CGImage,
        cropOrigin: CGPoint,
        pixelScale: CGFloat,
        strokes: [AnnotationStroke]
    ) -> CGImage? {
        guard !strokes.isEmpty else { return cropped }
        let width = cropped.width
        let height = cropped.height
        guard width > 0, height > 0,
              let colorSpace = cropped.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        context.interpolationQuality = .high
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))

        // 位图上下文默认 y 轴向上；把坐标系变成「左上原点、单位为点」，
        // 与选区视图坐标保持一致，再交给统一绘制函数。
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: pixelScale, y: -pixelScale)
        context.translateBy(x: -cropOrigin.x, y: -cropOrigin.y)
        draw(strokes, in: context)

        return context.makeImage()
    }
}