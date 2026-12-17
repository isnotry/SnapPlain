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
            if let image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "SnapPlain") {
                image.isTemplate = true
                button.image = image
                button.toolTip = "SnapPlain · ⌥⇧S 截图 · ⌥⇧V 清除文字格式"
            } else {
                button.title = "SP"
            }
        }

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        rebuild(menu)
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
        menu.addItem(makeItem("清除剪贴板文字格式（⌥⇧V）", #selector(cleanClipboard)))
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

    @objc private func cleanClipboard() {
        capture.cleanClipboardWithFeedback()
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
            title: "SnapPlain 0.1.0",
            message: "轻量截图 + 清除文字格式的 macOS 菜单栏工具。\n\n⌥⇧S  框选截图，松手复制到剪贴板\n⌥⇧V  把剪贴板的富文本清洗成纯文本\n\n开源 MIT · github.com/isnotry/SnapPlain"
        )
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}