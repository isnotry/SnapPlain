import AppKit

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let capture: CaptureController
    private let hotKeysOK: Bool

    init(capture: CaptureController, hotKeysOK: Bool) {
        self.capture = capture
        self.hotKeysOK = hotKeysOK
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            button.image = Self.makeStatusIcon()
            button.toolTip = "SnapPlain · ⌥⇧S 截图 · ⌥⇧V 粘贴为纯文本 · ⌥⇧O 文字识别"
        }

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        rebuild(menu)
    }

    /// 菜单栏模板图标：用代码画成和 App 图标同一套图形语言（取景框四角 + T + 两行文字线），
    /// `isTemplate = true` 让系统按浅色/深色菜单栏自动反色。
    private static func makeStatusIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            NSColor.black.setStroke()
            let path = NSBezierPath()
            path.lineWidth = 1.6
            path.lineCapStyle = .round
            path.lineJoinStyle = .round

            let inset: CGFloat = 1.6
            let arm: CGFloat = 3.4
            let minX = rect.minX + inset, maxX = rect.maxX - inset
            let minY = rect.minY + inset, maxY = rect.maxY - inset
            let corners: [(CGPoint, CGPoint, CGPoint)] = [
                (CGPoint(x: minX, y: minY + arm), CGPoint(x: minX, y: minY), CGPoint(x: minX + arm, y: minY)),
                (CGPoint(x: maxX - arm, y: minY), CGPoint(x: maxX, y: minY), CGPoint(x: maxX, y: minY + arm)),
                (CGPoint(x: maxX, y: maxY - arm), CGPoint(x: maxX, y: maxY), CGPoint(x: maxX - arm, y: maxY)),
                (CGPoint(x: minX + arm, y: maxY), CGPoint(x: minX, y: maxY), CGPoint(x: minX, y: maxY - arm))
            ]
            for (a, b, c) in corners {
                path.move(to: a)
                path.line(to: b)
                path.line(to: c)
            }
            // T
            path.move(to: CGPoint(x: 6.0, y: 6.5))
            path.line(to: CGPoint(x: 12.0, y: 6.5))
            path.move(to: CGPoint(x: 9.0, y: 6.5))
            path.line(to: CGPoint(x: 9.0, y: 10.2))
            // 两行文字线
            path.move(to: CGPoint(x: 6.2, y: 12.0))
            path.line(to: CGPoint(x: 11.8, y: 12.0))
            path.move(to: CGPoint(x: 6.2, y: 14.4))
            path.line(to: CGPoint(x: 10.2, y: 14.4))

            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    func menuWillOpen(_ menu: NSMenu) {
        rebuild(menu)
    }

    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()

        if !hotKeysOK {
            let warn = NSMenuItem(title: "⚠️ 热键注册失败（可能被其他软件占用）", action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
            menu.addItem(.separator())
        }

        menu.addItem(makeItem("截图（⌥⇧S）", #selector(takeScreenshot)))
        menu.addItem(makeItem("文字识别（⌥⇧O）", #selector(recognizeText)))
        menu.addItem(makeItem("粘贴为纯文本（⌥⇧V）", #selector(pastePlainText)))
        menu.addItem(.separator())

        let autoSave = makeItem("截图后自动存盘", #selector(toggleAutoSave))
        autoSave.state = Preferences.shared.autoSaveScreenshots ? .on : .off
        menu.addItem(autoSave)

        menu.addItem(makeItem("打开截图文件夹", #selector(openScreenshotFolder)))
        menu.addItem(.separator())

        let launch = makeItem("登录时启动", #selector(toggleLaunchAtLogin))
        launch.state = LaunchAtLogin.isEnabled ? .on : .off
        menu.addItem(launch)

        menu.addItem(makeItem("关于 SnapPlain", #selector(showAbout)))
        menu.addItem(.separator())
        menu.addItem(makeItem("退出 SnapPlain", #selector(quit), keyEquivalent: "q"))
    }

    private func makeItem(_ title: String, _ action: Selector, keyEquivalent: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        return item
    }

    // MARK: - 动作

    @objc private func takeScreenshot() {
        capture.startCapture()
    }

    @objc private func recognizeText() {
        capture.startCapture(mode: .ocr)
    }

    @objc private func pastePlainText() {
        PlainPaste.perform()
    }

    @objc private func toggleAutoSave() {
        Preferences.shared.autoSaveScreenshots.toggle()
    }

    @objc private func openScreenshotFolder() {
        let url = Preferences.shared.saveDirectoryURL
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    @objc private func toggleLaunchAtLogin() {
        LaunchAtLogin.toggle()
    }

    @objc private func showAbout() {
        Alerts.show(
            title: "SnapPlain 0.3.0",
            message: "轻量截图 + 文字识别 + 纯文本粘贴的 macOS 菜单栏工具。\n\n⌥⇧S  框选截图，松手复制到剪贴板\n⌥⇧O  框选识别图片文字，复制到剪贴板（本地 Vision，中英文）\n⌥⇧V  把剪贴板富文本洗成纯文本并直接粘贴（需辅助功能权限）\n\n开源 MIT · github.com/isnotry/SnapPlain"
        )
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}