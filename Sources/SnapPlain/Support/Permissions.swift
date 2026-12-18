import AppKit
import ApplicationServices

@MainActor
enum Permissions {
    // MARK: - 屏幕录制

    static func hasScreenRecording() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    // MARK: - 辅助功能

    static func hasAccessibility() -> Bool {
        AXIsProcessTrusted()
    }

    /// 没辅助功能权限时弹窗引导；返回 false 表示本次不能模拟按键。
    static func ensureAccessibility() -> Bool {
        if AXIsProcessTrusted() { return true }

        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        let alert = NSAlert()
        alert.messageText = L10n.t("需要「辅助功能」权限", "Accessibility Permission Needed")
        alert.informativeText = L10n.t(
            "「粘贴为纯文本」需要模拟一次 ⌘V，把洗好的纯文本直接贴进当前应用，这需要辅助功能权限。\n\n请到「系统设置 → 隐私与安全性 → 辅助功能」中勾选 SnapPlain；授权后如果没生效，请退出并重新打开应用。",
            "Paste as Plain Text simulates ⌘V to insert the cleaned text into the frontmost app, which requires Accessibility permission.\n\nEnable SnapPlain in System Settings → Privacy & Security → Accessibility. If it still doesn't work, quit and reopen the app."
        )
        alert.addButton(withTitle: L10n.t("打开系统设置", "Open System Settings"))
        alert.addButton(withTitle: L10n.t("稍后", "Later"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
        return false
    }

    /// 没权限时弹窗引导；返回 false 表示本次不能继续截图。
    static func ensureScreenRecording() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }

        // 首次调用会触发系统授权弹窗并把 App 加入列表
        _ = CGRequestScreenCaptureAccess()

        let alert = NSAlert()
        alert.messageText = L10n.t("需要「屏幕录制」权限", "Screen Recording Permission Needed")
        alert.informativeText = L10n.t(
            "SnapPlain 需要屏幕录制权限才能截取屏幕和框选识别文字。\n\n请到「系统设置 → 隐私与安全性 → 屏幕录制」中勾选 SnapPlain；授权后如果仍无法截图，请退出并重新打开应用。",
            "SnapPlain needs Screen Recording permission to capture the screen and select regions for OCR.\n\nEnable SnapPlain in System Settings → Privacy & Security → Screen Recording. If it still doesn't work, quit and reopen the app."
        )
        alert.addButton(withTitle: L10n.t("打开系统设置", "Open System Settings"))
        alert.addButton(withTitle: L10n.t("稍后", "Later"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            openScreenRecordingSettings()
        }
        return false
    }

    static func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}