import CoreGraphics
import Foundation

/// 一个不透明 sRGB 颜色，用于取色器展示色值与复制到剪贴板。
public struct SampledColor: Equatable, Sendable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// 大写十六进制色值，如 "#FFFFFF"。
    public var hexString: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }
}

/// 从冻结的屏幕画面里取色的纯函数工具（只依赖 CoreGraphics，可单测）。
public enum ColorSampler {
    /// 采样图片指定像素的颜色（换算为 sRGB；坐标越界时夹到最近的边缘像素；半透明像素合成到白底）。
    public static func sample(_ image: CGImage, pixelX: Int, pixelY: Int) -> SampledColor? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        let x = min(max(pixelX, 0), width - 1)
        let y = min(max(pixelY, 0), height - 1)
        guard let pixel = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return nil }

        var bytes = [UInt8](repeating: 0, count: 4)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: &bytes,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }
        ctx.interpolationQuality = .none
        ctx.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))

        // 位图是预乘 alpha；屏幕截图几乎都是不透明的，半透明像素按白底还原
        let alpha = Int(bytes[3])
        let remaining = 255 - alpha
        let r = min(255, Int(bytes[0]) + remaining)
        let g = min(255, Int(bytes[1]) + remaining)
        let b = min(255, Int(bytes[2]) + remaining)
        return SampledColor(red: UInt8(r), green: UInt8(g), blue: UInt8(b))
    }

    /// 采样视图坐标（左上原点、单位点）处的颜色；`pixelScale` 为像素 / 点。
    public static func sample(_ image: CGImage, viewPoint: CGPoint, pixelScale: CGFloat) -> SampledColor? {
        guard pixelScale > 0 else { return nil }
        let pixelX = Int((viewPoint.x * pixelScale).rounded(.down))
        let pixelY = Int((viewPoint.y * pixelScale).rounded(.down))
        return sample(image, pixelX: pixelX, pixelY: pixelY)
    }
}