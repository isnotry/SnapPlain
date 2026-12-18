import AppKit
import Carbon.HIToolbox

/// ⌥⇧V：把剪贴板里的富文本洗成纯文本，并直接在当前应用里模拟一次 ⌘V 粘贴出去。
@MainActor
enum PlainPaste {
    static func perform() {
        guard Permissions.ensureAccessibility() else { return }

        guard let result = ClipboardCleaner.clean() else {
            Toast.show("剪贴板里没有文字")
            return
        }

        Task { @MainActor in
            await waitForHotKeyRelease()
            postCommandV()
            Toast.show("已粘贴纯文本 · \(result.cleanedLength) 字")
        }
    }

    /// 等用户松开 ⌥⇧ 再发 ⌘V，避免热键的修饰键混进模拟按键里。
    private static func waitForHotKeyRelease() async {
        for _ in 0..<30 {
            let flags = CGEventSource.flagsState(.combinedSessionState)
            if !flags.contains(.maskShift) && !flags.contains(.maskAlternate) { break }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        // 再加一点余量，让目标应用的输入焦点稳定下来
        try? await Task.sleep(nanoseconds: 20_000_000)
    }

    private static func postCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
            return
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}