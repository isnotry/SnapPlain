import AppKit
import Carbon.HIToolbox

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBar: StatusBarController?
    private let capture = CaptureController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // ⌥⇧S 截图
        let shotOK = GlobalHotKeyCenter.shared.register(
            keyCode: UInt32(kVK_ANSI_S),
            modifiers: UInt32(optionKey | shiftKey)
        ) { [weak self] in
            self?.capture.startCapture()
        }

        // ⌥⇧V 洗成纯文本并直接粘贴
        let cleanOK = GlobalHotKeyCenter.shared.register(
            keyCode: UInt32(kVK_ANSI_V),
            modifiers: UInt32(optionKey | shiftKey)
        ) {
            PlainPaste.perform()
        }

        statusBar = StatusBarController(capture: capture, hotKeysOK: shotOK && cleanOK)
    }
}