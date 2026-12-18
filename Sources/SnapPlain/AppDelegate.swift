import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBar: StatusBarController?
    private let capture = CaptureController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        HotKeyManager.shared.setHandlers(
            screenshot: { [weak self] in
                self?.capture.startCapture(mode: .screenshot)
            },
            ocr: { [weak self] in
                self?.capture.startCapture(mode: .ocr)
            },
            plainPaste: {
                PlainPaste.perform()
            }
        )
        HotKeyManager.shared.applyAll()

        statusBar = StatusBarController(capture: capture)
    }

    /// 应用已在运行时再次从 Finder / `open` 打开：直接弹出设置窗口。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindowController.shared.show()
        return false
    }
}