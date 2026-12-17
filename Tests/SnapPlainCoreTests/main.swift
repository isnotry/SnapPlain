import Foundation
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

print(failures == 0 ? "All \(passed) checks passed ✅" : "\(failures) failed, \(passed) passed ❌")
exit(failures == 0 ? 0 : 1)
