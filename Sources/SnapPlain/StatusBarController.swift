import AppKit

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let capture: CaptureController

    init(capture: CaptureController) {
        self.capture = capture
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            button.image = Self.makeStatusIcon()
        }
        refreshTooltip()

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        rebuild(menu)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshTooltip),
            name: .snapPlainLanguageChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshTooltip),
            name: .snapPlainHotKeysChanged,
            object: nil
        )
    }

    @objc private func refreshTooltip() {
        let shot = Preferences.shared.combo(for: .screenshot).displayString
        let ocr = Preferences.shared.combo(for: .ocr).displayString
        let paste = Preferences.shared.combo(for: .plainPaste).displayString
        statusItem.button?.toolTip = L10n.t(
            "SnapPlain · \(shot) 截图 · \(paste) 粘贴为纯文本 · \(ocr) 文字识别",
            "SnapPlain · \(shot) screenshot · \(paste) paste as plain text · \(ocr) text OCR"
        )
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
        refreshTooltip()

        if !HotKeyManager.shared.allRegistered {
            let names = HotKeyManager.shared.failedActions.map(\.title).joined(separator: "、")
            let title = L10n.t(
                "⚠️ 热键注册失败：\(names)（可能被其他软件占用）",
                "⚠️ Hotkey registration failed: \(names) (may be taken by another app)"
            )
            let warn = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
            menu.addItem(.separator())
        }

        menu.addItem(makeHotKeyItem(.screenshot, title: L10n.t("截图", "Screenshot"), action: #selector(takeScreenshot)))
        menu.addItem(makeHotKeyItem(.ocr, title: L10n.t("文字识别", "Text OCR"), action: #selector(recognizeText)))
        menu.addItem(makeHotKeyItem(.plainPaste, title: L10n.t("粘贴为纯文本", "Paste as Plain Text"), action: #selector(pastePlainText)))
        menu.addItem(.separator())

        menu.addItem(makeItem(L10n.t("设置…", "Settings…"), #selector(openSettings), keyEquivalent: ",", modifiers: [.command]))
        menu.addItem(.separator())

        let autoSave = makeItem(L10n.t("截图后自动存盘", "Auto-save screenshots"), #selector(toggleAutoSave))
        autoSave.state = Preferences.shared.autoSaveScreenshots ? .on : .off
        menu.addItem(autoSave)

        menu.addItem(makeItem(L10n.t("打开截图文件夹", "Open Screenshots Folder"), #selector(openScreenshotFolder)))
        menu.addItem(.separator())

        let launch = makeItem(L10n.t("登录时启动", "Launch at Login"), #selector(toggleLaunchAtLogin))
        launch.state = LaunchAtLogin.isEnabled ? .on : .off
        menu.addItem(launch)

        menu.addItem(makeItem(L10n.t("关于 SnapPlain", "About SnapPlain"), #selector(showAbout)))
        menu.addItem(.separator())
        menu.addItem(makeItem(L10n.t("退出 SnapPlain", "Quit SnapPlain"), #selector(quit), keyEquivalent: "q", modifiers: [.command]))
    }

    private func makeItem(
        _ title: String,
        _ action: Selector,
        keyEquivalent: String = "",
        modifiers: NSEvent.ModifierFlags = []
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        if !keyEquivalent.isEmpty {
            item.keyEquivalentModifierMask = modifiers
        }
        item.target = self
        return item
    }

    /// 全局热键用菜单自带的右侧快捷键样式显示（和「设置」「退出」一致，右对齐显灰）。
    private func makeHotKeyItem(_ action: HotKeyAction, title: String, action selector: Selector) -> NSMenuItem {
        let combo = Preferences.shared.combo(for: action)
        if let equivalent = combo.menuKeyEquivalent {
            return makeItem(title, selector, keyEquivalent: equivalent, modifiers: combo.menuModifierMask)
        }
        return makeItem("\(title)（\(combo.displayString)）", selector)
    }

    // MARK: - 动作

    @objc private func takeScreenshot() {
        scheduleCapture(.screenshot)
    }

    @objc private func recognizeText() {
        scheduleCapture(.ocr)
    }

    /// 菜单项的 action 是在菜单关闭动画尚未结束时触发的，立刻盖遮罩会被菜单跟踪循环挡住；
    /// 稍等菜单彻底收起再进入截图/识别模式。
    private func scheduleCapture(_ mode: CaptureMode) {
        statusItem.menu?.cancelTracking()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.capture.startCapture(mode: mode)
        }
    }

    @objc private func pastePlainText() {
        PlainPaste.perform()
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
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
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.4.0"
        let shot = Preferences.shared.combo(for: .screenshot).displayString
        let ocr = Preferences.shared.combo(for: .ocr).displayString
        let paste = Preferences.shared.combo(for: .plainPaste).displayString
        let message = L10n.t(
            "轻量截图 + 文字识别 + 纯文本粘贴的 macOS 菜单栏工具。\n\n\(shot)  框选截图，松手复制到剪贴板\n\(ocr)  框选识别图片文字，复制到剪贴板（本地 Vision，中英文）\n\(paste)  把剪贴板富文本洗成纯文本并直接粘贴（需辅助功能权限）\n\n开源 MIT · github.com/isnotry/SnapPlain",
            "A lightweight macOS menu-bar tool for screenshots, text OCR, and plain-text pasting.\n\n\(shot)  Drag to capture — release to copy to clipboard\n\(ocr)  Drag to OCR on-screen text into clipboard (on-device Vision, Chinese + English)\n\(paste)  Strip clipboard rich text and paste it directly (needs Accessibility)\n\nOpen source MIT · github.com/isnotry/SnapPlain"
        )
        Alerts.show(title: "SnapPlain \(version)", message: message)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}