import Foundation

/// 把富文本剥出来的文字清洗成干净的纯文本。纯函数，无副作用，方便单测。
public enum TextSanitizer {
    public struct Options: Equatable, Sendable {
        /// 去掉零宽字符（U+200B/200C/200D/FEFF/2060）
        public var stripZeroWidth: Bool
        /// 不换行空格、窄空格等归一成普通空格
        public var normalizeSpaces: Bool
        /// 每行去首尾空白（含行尾空格）
        public var trimLines: Bool
        /// 连续空行合并成一个空行
        public var collapseBlankLines: Bool

        public init(
            stripZeroWidth: Bool = true,
            normalizeSpaces: Bool = true,
            trimLines: Bool = true,
            collapseBlankLines: Bool = true
        ) {
            self.stripZeroWidth = stripZeroWidth
            self.normalizeSpaces = normalizeSpaces
            self.trimLines = trimLines
            self.collapseBlankLines = collapseBlankLines
        }

        public static let `default` = Options()
    }

    public static func sanitize(_ raw: String, options: Options = .default) -> String {
        var text = raw

        // 统一换行
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\r", with: "\n")

        if options.stripZeroWidth {
            // 注意：ZWJ(U+200D) 会把前后字母粘成一个字形簇，必须按 Unicode 标量过滤，
            // 用 replacingOccurrences 是匹配不到的。
            let zeroWidth: Set<Unicode.Scalar> = ["\u{200B}", "\u{200C}", "\u{200D}", "\u{FEFF}", "\u{2060}"]
            let filtered = text.unicodeScalars.filter { !zeroWidth.contains($0) }
            text = String(String.UnicodeScalarView(filtered))
        }

        if options.normalizeSpaces {
            // U+00A0 不换行空格、U+2007 数字空格、U+202F 窄不换行空格 → 普通空格
            for scalar in ["\u{00A0}", "\u{2007}", "\u{202F}"] {
                text = text.replacingOccurrences(of: scalar, with: " ")
            }
        }

        var lines = text.components(separatedBy: "\n")

        if options.trimLines {
            lines = lines.map { line in
                var l = line
                while let last = l.last, last == " " || last == "\t" {
                    l.removeLast()
                }
                while let first = l.first, first == " " || first == "\t" {
                    l.removeFirst()
                }
                return l
            }
        }

        if options.collapseBlankLines {
            var collapsed: [String] = []
            var blankRun = 0
            for line in lines {
                if line.isEmpty {
                    blankRun += 1
                    if blankRun <= 1 {
                        collapsed.append(line)
                    }
                } else {
                    blankRun = 0
                    collapsed.append(line)
                }
            }
            lines = collapsed
        }

        // 去掉开头和结尾的空行
        while let first = lines.first, first.isEmpty { lines.removeFirst() }
        while let last = lines.last, last.isEmpty { lines.removeLast() }

        return lines.joined(separator: "\n")
    }
}