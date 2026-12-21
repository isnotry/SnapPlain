import Foundation
import CoreGraphics
import SnapPlainCore

var failures = 0
var passed = 0

func expectEqual(_ actual: String, _ expected: String, _ label: String, file: StaticString = #file, line: UInt = #line) {
    if actual == expected {
        passed += 1
    } else {
        failures += 1
        print("FAIL [\(label)] \(file):\(line)\n  expected: \(expected.debugDescription)\n  actual:   \(actual.debugDescription)")
    }
}

// 空串与纯空白
expectEqual(TextSanitizer.sanitize(""), "", "empty")
expectEqual(TextSanitizer.sanitize("  \n\n \n"), "", "whitespace only")

// 普通文本不动
let plain = "第一行\n第二行\n\n第三段"
expectEqual(TextSanitizer.sanitize(plain), plain, "plain untouched")

// 换行统一
expectEqual(TextSanitizer.sanitize("a\r\nb\rc"), "a\nb\nc", "normalize newlines")

// 零宽字符
expectEqual(TextSanitizer.sanitize("a\u{200B}b\u{FEFF}c\u{200D}d"), "abcd", "strip zero width")

// 不换行空格 / 窄空格 / 数字空格
expectEqual(TextSanitizer.sanitize("a\u{00A0}b\u{202F}c\u{2007}d"), "a b c d", "normalize spaces")

// 每行去首尾空白
expectEqual(TextSanitizer.sanitize("  hello  \n\tworld\t"), "hello\nworld", "trim lines")

// 连续空行合并
expectEqual(TextSanitizer.sanitize("a\n\n\n\nb"), "a\n\nb", "collapse blank lines")
expectEqual(TextSanitizer.sanitize("a\n\n \n\nb"), "a\n\nb", "collapse blank lines with spaces")

// 首尾空行去掉
expectEqual(TextSanitizer.sanitize("\n\n a\n\n"), "a", "trim outer blank lines")

// 全部关掉
let opts = TextSanitizer.Options(stripZeroWidth: false, normalizeSpaces: false, trimLines: false, collapseBlankLines: false)
let raw = "  a\u{200B}\u{00A0}\n\n\nb  "
expectEqual(TextSanitizer.sanitize(raw, options: opts), raw, "options off")

// 网页复制典型输入
expectEqual(TextSanitizer.sanitize("标题\u{00A0}\n\n\n  正文第一段   \n正文第二段\n"), "标题\n\n正文第一段\n正文第二段", "rich text typical")

// 缩进不被误删中间空格
expectEqual(TextSanitizer.sanitize("  a  b  "), "a  b", "keep inner spaces")

// MARK: - 画笔渲染

func expectTrue(_ condition: Bool, _ label: String, file: StaticString = #file, line: UInt = #line) {
    if condition {
        passed += 1
    } else {
        failures += 1
        print("FAIL [\(label)] \(file):\(line)")
    }
}

func makeTestImage(width: Int, height: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()!
}

func samplePixel(_ image: CGImage, x: Int, yFromTop: Int) -> (red: Int, green: Int, blue: Int, alpha: Int) {
    let width = image.width
    let height = image.height
    var data = [UInt8](repeating: 0, count: width * height * 4)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: &data,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let offset = (yFromTop * width + x) * 4
    return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]), Int(data[offset + 3]))
}

let emptyPath = AnnotationRenderer.path(for: [])
expectTrue(emptyPath.isEmpty, "empty stroke path is empty")

let singlePath = AnnotationRenderer.path(for: [CGPoint(x: 1, y: 1)])
let singleBounds = singlePath.boundingBox
expectTrue(!singlePath.isEmpty && singleBounds.width == 0 && singleBounds.height == 0, "single point path")

let twoPointPath = AnnotationRenderer.path(for: [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 5)])
let twoPointBounds = twoPointPath.boundingBox
expectTrue(twoPointBounds.width == 10 && twoPointBounds.height == 5, "two point path bounds")

let smoothPath = AnnotationRenderer.path(for: [
    CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 10), CGPoint(x: 20, y: 0), CGPoint(x: 30, y: 10)
])
expectTrue(!smoothPath.isEmpty && smoothPath.boundingBox.width == 30, "smooth path spans points")

// 裁剪图 20×20 像素；视图坐标 origin (10, 20)、倍率 2 → 对应视图 10×10 点。
// 在视图 (12, 23) → (18, 23) 画一条 2pt 红横线：换算成像素是 x 4..16、距顶部 y 6。
let baseImage = makeTestImage(width: 20, height: 20)
let red = AnnotationColor(red: 1, green: 0, blue: 0)
let stroke = AnnotationStroke(
    points: [CGPoint(x: 12, y: 23), CGPoint(x: 18, y: 23)],
    color: red,
    lineWidth: 2
)
let flattened = AnnotationRenderer.flatten(
    cropped: baseImage,
    cropOrigin: CGPoint(x: 10, y: 20),
    pixelScale: 2,
    strokes: [stroke]
)
expectTrue(flattened != nil, "flatten returns image")
if let flattened {
    expectTrue(flattened.width == 20 && flattened.height == 20, "flatten preserves pixel size")
    let onLine = samplePixel(flattened, x: 10, yFromTop: 6)
    expectTrue(onLine.red > 200 && onLine.green < 60 && onLine.blue < 60, "stroke painted red at expected top-half position")
    let below = samplePixel(flattened, x: 10, yFromTop: 15)
    expectTrue(below.red < 30 && below.green < 30 && below.blue < 30, "stroke does not leak to bottom half")
    let leftOfLine = samplePixel(flattened, x: 1, yFromTop: 6)
    expectTrue(leftOfLine.red < 30, "stroke respects crop origin offset")
}

// 单击一个点 → 落一个圆点
let dotStroke = AnnotationStroke(points: [CGPoint(x: 5, y: 5)], color: red, lineWidth: 4)
if let dotted = AnnotationRenderer.flatten(
    cropped: baseImage,
    cropOrigin: .zero,
    pixelScale: 1,
    strokes: [dotStroke]
) {
    let center = samplePixel(dotted, x: 5, yFromTop: 5)
    expectTrue(center.red > 200, "single-point stroke draws a dot")
    let corner = samplePixel(dotted, x: 15, yFromTop: 15)
    expectTrue(corner.red < 30, "dot stays local")
}

// 无笔画时直接返回原图
let untouched = AnnotationRenderer.flatten(
    cropped: baseImage,
    cropOrigin: .zero,
    pixelScale: 2,
    strokes: []
)
expectTrue(untouched === baseImage, "empty strokes returns original image")

// MARK: - 取色器

expectEqual(SampledColor(red: 255, green: 255, blue: 255).hexString, "#FFFFFF", "hex white")
expectEqual(SampledColor(red: 46, green: 112, blue: 235).hexString, "#2E70EB", "hex blue")
expectEqual(SampledColor(red: 0, green: 0, blue: 0).hexString, "#000000", "hex black")

// 2×2 四色图：左上红、右上绿、左下蓝、右下白（CGContext 原点在左下，y=1 是顶行）
func makeColorTestImage() -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: 2,
        height: 2,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 1, width: 1, height: 1))
    ctx.setFillColor(CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1))
    ctx.fill(CGRect(x: 1, y: 1, width: 1, height: 1))
    ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 1, y: 0, width: 1, height: 1))
    return ctx.makeImage()!
}

let colorImage = makeColorTestImage()
expectEqual(ColorSampler.sample(colorImage, pixelX: 0, pixelY: 0)?.hexString ?? "nil", "#FF0000", "sample top-left red")
expectEqual(ColorSampler.sample(colorImage, pixelX: 1, pixelY: 0)?.hexString ?? "nil", "#00FF00", "sample top-right green")
expectEqual(ColorSampler.sample(colorImage, pixelX: 0, pixelY: 1)?.hexString ?? "nil", "#0000FF", "sample bottom-left blue")
expectEqual(ColorSampler.sample(colorImage, pixelX: 1, pixelY: 1)?.hexString ?? "nil", "#FFFFFF", "sample bottom-right white")
expectEqual(ColorSampler.sample(colorImage, pixelX: -5, pixelY: 99)?.hexString ?? "nil", "#0000FF", "out-of-bounds clamps to edge")

// 视图坐标（点）→ 像素：倍率 2 时 (0.5, 0.5) 落在像素 (1, 1)
expectEqual(
    ColorSampler.sample(colorImage, viewPoint: CGPoint(x: 0.5, y: 0.5), pixelScale: 2)?.hexString ?? "nil",
    "#FFFFFF",
    "view point maps with pixel scale"
)
expectEqual(
    ColorSampler.sample(colorImage, viewPoint: CGPoint(x: 0.1, y: 0.1), pixelScale: 2)?.hexString ?? "nil",
    "#FF0000",
    "view point top-left maps to red"
)
expectTrue(ColorSampler.sample(colorImage, viewPoint: .zero, pixelScale: 0) == nil, "zero scale returns nil")

// 半透明像素合成到白底：50% 黑 + 白底 = #808080 左右
func makeHalfBlackImage() -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: 1,
        height: 1,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.clear(CGRect(x: 0, y: 0, width: 1, height: 1))
    ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.5))
    ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
    return ctx.makeImage()!
}
let halfBlack = ColorSampler.sample(makeHalfBlackImage(), pixelX: 0, pixelY: 0)
expectTrue(halfBlack.map { $0.red >= 125 && $0.red <= 130 && $0.red == $0.green && $0.green == $0.blue } ?? false, "semi-transparent composites over white")

print(failures == 0 ? "All \(passed) checks passed ✅" : "\(failures) failed, \(passed) passed ❌")
exit(failures == 0 ? 0 : 1)
