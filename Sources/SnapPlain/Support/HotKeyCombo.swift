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

    /// 给菜单项右侧显示用的按键字符（字母小写 + 修饰键掩码由 AppKit 自动显示成 ⌥⇧S 这样的形式）。
    var menuKeyEquivalent: String? {
        switch Int(keyCode) {
        case kVK_Return: return "\r"
        case kVK_Tab: return "\t"
        case kVK_Space: return " "
        case kVK_Delete: return "\u{8}"
        case kVK_ForwardDelete: return "\u{7F}"
        case kVK_Escape: return "\u{1B}"
        case kVK_LeftArrow: return Self.functionKeyString(NSLeftArrowFunctionKey)
        case kVK_RightArrow: return Self.functionKeyString(NSRightArrowFunctionKey)
        case kVK_DownArrow: return Self.functionKeyString(NSDownArrowFunctionKey)
        case kVK_UpArrow: return Self.functionKeyString(NSUpArrowFunctionKey)
        case kVK_Home: return Self.functionKeyString(NSHomeFunctionKey)
        case kVK_End: return Self.functionKeyString(NSEndFunctionKey)
        case kVK_PageUp: return Self.functionKeyString(NSPageUpFunctionKey)
        case kVK_PageDown: return Self.functionKeyString(NSPageDownFunctionKey)
        case kVK_F1: return Self.functionKeyString(NSF1FunctionKey)
        case kVK_F2: return Self.functionKeyString(NSF2FunctionKey)
        case kVK_F3: return Self.functionKeyString(NSF3FunctionKey)
        case kVK_F4: return Self.functionKeyString(NSF4FunctionKey)
        case kVK_F5: return Self.functionKeyString(NSF5FunctionKey)
        case kVK_F6: return Self.functionKeyString(NSF6FunctionKey)
        case kVK_F7: return Self.functionKeyString(NSF7FunctionKey)
        case kVK_F8: return Self.functionKeyString(NSF8FunctionKey)
        case kVK_F9: return Self.functionKeyString(NSF9FunctionKey)
        case kVK_F10: return Self.functionKeyString(NSF10FunctionKey)
        case kVK_F11: return Self.functionKeyString(NSF11FunctionKey)
        case kVK_F12: return Self.functionKeyString(NSF12FunctionKey)
        default: break
        }
        guard let translated = KeyName.baseCharacter(for: keyCode), translated.count == 1 else {
            return nil
        }
        return translated.lowercased()
    }

    var menuModifierMask: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return flags
    }

    private static func functionKeyString(_ code: Int) -> String? {
        UnicodeScalar(UInt16(code)).map { String(Character($0)) }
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
        if let translated = baseCharacter(for: keyCode) {
            return translated.uppercased()
        }
        return "Key \(keyCode)"
    }

    static func baseCharacter(for keyCode: UInt32) -> String? {
        translate(keyCode: UInt16(keyCode))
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