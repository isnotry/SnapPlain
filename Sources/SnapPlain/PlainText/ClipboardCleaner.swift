import AppKit
import SnapPlainCore

/// 把剪贴板里的富文本剥成纯文本，只保留 plain string 一种类型。
enum ClipboardCleaner {
    struct Result {
        let originalLength: Int
        let cleanedLength: Int
    }

    /// 剪贴板里没有文字时返回 nil。
    @MainActor
    static func clean() -> Result? {
        let pb = NSPasteboard.general
        guard let raw = extractPlainText(from: pb), !raw.isEmpty else { return nil }

        let cleaned = TextSanitizer.sanitize(raw)
        pb.clearContents()
        pb.setString(cleaned, forType: .string)
        return Result(originalLength: raw.count, cleanedLength: cleaned.count)
    }

    @MainActor
    private static func extractPlainText(from pb: NSPasteboard) -> String? {
        if let string = pb.string(forType: .string), !string.isEmpty {
            return string
        }
        if let data = pb.data(forType: .rtf),
           let attributed = try? NSAttributedString(
               data: data,
               options: [.documentType: NSAttributedString.DocumentType.rtf],
               documentAttributes: nil
           ),
           !attributed.string.isEmpty {
            return attributed.string
        }
        if let data = pb.data(forType: .html),
           let attributed = try? NSAttributedString(
               data: data,
               options: [
                   .documentType: NSAttributedString.DocumentType.html,
                   .characterEncoding: String.Encoding.utf8.rawValue
               ],
               documentAttributes: nil
           ),
           !attributed.string.isEmpty {
            return attributed.string
        }
        return nil
    }
}