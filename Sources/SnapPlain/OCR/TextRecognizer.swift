import CoreGraphics
import Foundation
import Vision

/// 用系统自带的 Vision 框架做本地文字识别，支持简体中文和英文，不联网、不引第三方库。
enum TextRecognizer {
    /// 识别图片里的文字，按从上到下、从左到右的顺序拼成纯文本；没识别到返回空字符串。
    static func recognize(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])

        let items: [(text: String, box: CGRect)] = (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return (text, observation.boundingBox)
        }
        return orderedText(items)
    }

    /// Vision 的 boundingBox 是归一化坐标（原点左下）。按纵向中心分行，行内按横向位置排序。
    static func orderedText(_ items: [(text: String, box: CGRect)]) -> String {
        guard !items.isEmpty else { return "" }

        // 从上到下（midY 越大越靠上）
        let sorted = items.sorted { $0.box.midY > $1.box.midY }
        var rows: [[(text: String, box: CGRect)]] = []
        for item in sorted {
            let rowIndex = rows.firstIndex { row in
                guard let ref = row.first?.box else { return false }
                let tolerance = max(ref.height, item.box.height) * 0.5
                return abs(ref.midY - item.box.midY) <= tolerance
            }
            if let rowIndex {
                rows[rowIndex].append(item)
            } else {
                rows.append([item])
            }
        }

        return rows
            .map { row in
                let parts = row
                    .sorted { $0.box.minX < $1.box.minX }
                    .map { $0.text }
                return join(parts)
            }
            .joined(separator: "\n")
    }

    /// 同一行里的相邻片段：两边都是中文就直接拼，否则补一个空格。
    private static func join(_ parts: [String]) -> String {
        var result = ""
        for part in parts {
            if result.isEmpty {
                result = part
                continue
            }
            if let last = result.unicodeScalars.last,
               let first = part.unicodeScalars.first,
               isCJK(last) || isCJK(first) {
                result += part
            } else {
                result += " " + part
            }
        }
        return result
    }

    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3000...0x303F, // CJK 标点
             0x3400...0x4DBF, // 扩展 A
             0x4E00...0x9FFF, // 基本汉字
             0xFF00...0xFFEF: // 全角符号
            return true
        default:
            return false
        }
    }
}