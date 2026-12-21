import AppKit
import SnapPlainCore

/// 画笔可选颜色与粗细。
enum BrushPalette {
    static let colors: [AnnotationColor] = [
        AnnotationColor(red: 1.00, green: 0.23, blue: 0.19), // 红
        AnnotationColor(red: 1.00, green: 0.84, blue: 0.04), // 黄
        AnnotationColor(red: 0.04, green: 0.52, blue: 1.00), // 蓝
        AnnotationColor(red: 0.19, green: 0.82, blue: 0.35), // 绿
        AnnotationColor(red: 1.00, green: 1.00, blue: 1.00), // 白
        AnnotationColor(red: 0.12, green: 0.12, blue: 0.12)  // 黑
    ]

    /// 线宽单位：点（Retina 上自动乘像素倍率）。
    static let lineWidths: [CGFloat] = [2, 4, 8]
    static let defaultColorIndex = 0
    static let defaultWidthIndex = 1
}

extension NSColor {
    convenience init(annotationColor: AnnotationColor) {
        self.init(
            srgbRed: annotationColor.red,
            green: annotationColor.green,
            blue: annotationColor.blue,
            alpha: annotationColor.alpha
        )
    }
}