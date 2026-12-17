import AppKit

@MainActor
enum Permissions {
    static func hasScreenRecording() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// 没权限时弹窗引导；返回 false 表示本次不能继续截图。
    static func ensureScreenRecording() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }

        // 首次调用会触发系统授权弹窗并把 App 加入列表
        _ = CGRequestScreenCaptureAccess()

        let alert = NSAlert()
        alert.messageText = "需要「屏幕录制」权限"
        alert.informativeText = "SnapPlain 需要屏幕录制权限才能截取屏幕。\n\n请到「系统设置 → 隐私与安全性 → 屏幕录制」中勾选 SnapPlain；授权后如果仍无法截图，请退出并重新打开应用。"
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "稍后")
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