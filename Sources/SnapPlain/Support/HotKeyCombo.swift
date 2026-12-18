import AppKit
import Carbon.HIToolbox

enum HotKeyAction: String, CaseIterable {
    case screenshot
    case ocr
    case plainPaste

    var defaultCombo: HotKeyCombo {
        switch self {
        case .screenshot:
            return HotKeyCombo(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(optionKey | shiftKey))
        case .ocr:
            return HotKeyCombo(keyCode: UInt32(kVK_ANSI_O), modifiers: UInt32(optionKey | shiftKey))
        case .plainPaste:
            return HotKeyCombo(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(optionKey | shiftKey))
        }
    }

    var title: String {
        switch self {
        case .screenshot:
            return L10n.t("截图", "Screenshot")
        case .ocr:
            return L10n.t("文字识别", "Text OCR")
        case .plainPaste:
            return L10n.t("粘贴为纯文本", "Paste as plain text")
        }
    }
}

extension Notification.Name {
    static let snapPlainHotKeysChanged = Notification.Name("SnapPlainHotKeysChanged")
}

/// 一组全局快捷键：Carbon 键码 + Carbon 修饰键掩码（controlKey/optionKey/shiftKey/cmdKey）。
struct HotKeyCombo: Equatable {
    var keyCode: UInt32
    var modifiers: UInt32

    var displayString: String {
        var result = ""
        if modifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        result += KeyName.name(for: keyCode)
        return result
    }

    var hasStrongModifier: Bool {
        modifiers & UInt32(controlKey | optionKey | cmdKey) != 0
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        let f = flags.intersection(.deviceIndependentFlagsMask)
        var m: UInt32 = 0
        if f.contains(.control) { m |= UInt32(controlKey) }
        if f.contains(.option) { m |= UInt32(optionKey) }
        if f.contains(.shift) { m |= UInt32(shiftKey) }
        if f.contains(.command) { m |= UInt32(cmdKey) }
        return m
    }

    static func modifierSymbols(from flags: NSEvent.ModifierFlags) -> String {
        let f = flags.intersection(.deviceIndependentFlagsMask)
        var s = ""
        if f.contains(.control) { s += "⌃" }
        if f.contains(.option) { s += "⌥" }
        if f.contains(.shift) { s += "⇧" }
        if f.contains(.command) { s += "⌘" }
        return s
    }
}

enum KeyName {
    private static let special: [Int: String] = [
        kVK_Return: "↩",
        kVK_Tab: "⇥",
        kVK_Space: "Space",
        kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦",
        kVK_Escape: "⎋",
        kVK_LeftArrow: "←",
        kVK_RightArrow: "→",
        kVK_DownArrow: "↓",
        kVK_UpArrow: "↑",
        kVK_Home: "↖",
        kVK_End: "↘",
        kVK_PageUp: "⇞",
        kVK_PageDown: "⇟",
        kVK_F1: "F1",
        kVK_F2: "F2",
        kVK_F3: "F3",
        kVK_F4: "F4",
        kVK_F5: "F5",
        kVK_F6: "F6",
        kVK_F7: "F7",
        kVK_F8: "F8",
        kVK_F9: "F9",
        kVK_F10: "F10",
        kVK_F11: "F11",
        kVK_F12: "F12"
    ]

    static func name(for keyCode: UInt32) -> String {
        if let name = special[Int(keyCode)] {
            return name
        }
        if let translated = translate(keyCode: UInt16(keyCode)) {
            return translated
        }
        return "Key \(keyCode)"
    }

    /// 用当前键盘布局把键码翻译成字符（比如 S → S，1 → 1，/ → /）。
    private static func translate(keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer -> String? in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            var deadKeyState: UInt32 = 0
            var chars = [UniChar](repeating: 0, count: 4)
            var length = 0
            let status = UCKeyTranslate(
                layout,
                keyCode,
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                4,
                &length,
                &chars
            )
            guard status == noErr, length > 0 else { return nil }
            let text = String(utf16CodeUnits: chars, count: length).uppercased()
            return text.isEmpty ? nil : text
        }
    }
}