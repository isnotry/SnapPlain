import AppKit

@MainActor
final class StatusBarController: NSObject, NSWindowDelegate {
    private let statusItem: NSStatusItem
    private let capture: CaptureController
    private var panel: MenuPanel?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var lastHideTime = Date.distantPast

    private let rowWidth: CGFloat = 260
    private let panelPadding: CGFloat = 6

    init(capture: CaptureController) {
        self.capture = capture
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            button.image = Self.makeStatusIcon()
            button.target = self
            button.action = #selector(togglePanel)
        }
        refreshTooltip()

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

    // MARK: - 面板

    @objc private func togglePanel() {
        if let panel, panel.isVisible {
            hidePanel()
            return
        }
        // 点击状态栏图标时可能先触发 windowDidResignKey 把面板收起，避免同一次点击又立刻弹开
        if Date().timeIntervalSince(lastHideTime) < 0.2 { return }
        showPanel()
    }

    private func showPanel() {
        refreshTooltip()
        let entries = buildEntries()

        var height: CGFloat = 10 // 上下各 5pt 内边距
        for entry in entries {
            switch entry {
            case .item: height += 26
            case .separator: height += 9
            }
        }
        let panelWidth = rowWidth + panelPadding * 2

        let effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: panelWidth, height: height))
        effect.material = .menu
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 10
        effect.layer?.masksToBounds = true

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: panelPadding),
            stack.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -panelPadding),
            stack.topAnchor.constraint(equalTo: effect.topAnchor, constant: 5),
            stack.bottomAnchor.constraint(equalTo: effect.bottomAnchor, constant: -5)
        ])

        for entry in entries {
            let view: NSView
            let entryHeight: CGFloat
            switch entry {
            case .item(let title, let shortcut, let checked, let action):
                view = MenuRowView(title: title, shortcut: shortcut, checked: checked, action: action)
                entryHeight = 26
            case .separator:
                view = MenuSeparatorView()
                entryHeight = 9
            }
            view.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(view)
            NSLayoutConstraint.activate([
                view.widthAnchor.constraint(equalTo: stack.widthAnchor),
                view.heightAnchor.constraint(equalToConstant: entryHeight)
            ])
        }

        let panel = self.panel ?? MenuPanel(
            contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        self.panel = panel
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        panel.isMovableByWindowBackground = false
        panel.delegate = self
        panel.contentView = effect
        panel.setContentSize(NSSize(width: panelWidth, height: height))

        // 贴着状态栏图标下方弹出，并夹在屏幕可见区域内
        let buttonFrame = statusItem.button?.window?.frame
            ?? NSRect(x: (NSScreen.main?.frame.maxX ?? 1440) - 48, y: (NSScreen.main?.frame.maxY ?? 900) - 30, width: 24, height: 24)
        var origin = CGPoint(x: buttonFrame.midX - panelWidth / 2, y: buttonFrame.minY - height - 4)
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(buttonFrame) }) ?? NSScreen.main {
            let visible = screen.visibleFrame
            origin.x = min(max(origin.x, visible.minX + 6), visible.maxX - panelWidth - 6)
            if origin.y < visible.minY + 6 { origin.y = visible.minY + 6 }
        }
        panel.setFrameOrigin(origin)

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.hidePanel() }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Esc
                self?.hidePanel()
                return nil
            }
            return event
        }
    }

    private func hidePanel() {
        removeMonitors()
        guard let panel, panel.isVisible else { return }
        lastHideTime = Date()
        panel.delegate = nil
        panel.orderOut(nil)
    }

    private func removeMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        hidePanel()
    }

    // MARK: - 菜单内容

    private func buildEntries() -> [MenuPanelEntry] {
        var entries: [MenuPanelEntry] = []

        if !HotKeyManager.shared.allRegistered {
            let names = HotKeyManager.shared.failedActions.map(\.title).joined(separator: "、")
            let title = L10n.t(
                "⚠️ 热键注册失败：\(names)（可能被其他软件占用）",
                "⚠️ Hotkey registration failed: \(names) (may be taken by another app)"
            )
            entries.append(.item(title: title, shortcut: nil, checked: nil, action: {}))
            entries.append(.separator)
        }

        let shotCombo = Preferences.shared.combo(for: .screenshot).displayString
        let ocrCombo = Preferences.shared.combo(for: .ocr).displayString
        let pasteCombo = Preferences.shared.combo(for: .plainPaste).displayString

        entries.append(.item(
            title: L10n.t("截图", "Screenshot"),
            shortcut: shotCombo,
            checked: nil,
            action: { [weak self] in self?.performAndHide { $0.takeScreenshot() } }
        ))
        entries.append(.item(
            title: L10n.t("文字识别", "Text OCR"),
            shortcut: ocrCombo,
            checked: nil,
            action: { [weak self] in self?.performAndHide { $0.recognizeText() } }
        ))
        entries.append(.item(
            title: L10n.t("粘贴为纯文本", "Paste as Plain Text"),
            shortcut: pasteCombo,
            checked: nil,
            action: { [weak self] in self?.performAndHide { $0.pastePlainText() } }
        ))
        entries.append(.separator)

        entries.append(.item(
            title: L10n.t("设置…", "Settings…"),
            shortcut: "⌘,",
            checked: nil,
            action: { [weak self] in self?.performAndHide { $0.openSettings() } }
        ))
        entries.append(.separator)

        entries.append(.item(
            title: L10n.t("截图后自动存盘", "Auto-save screenshots"),
            shortcut: nil,
            checked: Preferences.shared.autoSaveScreenshots,
            action: { [weak self] in self?.performAndHide { $0.toggleAutoSave() } }
        ))
        entries.append(.item(
            title: L10n.t("打开截图文件夹", "Open Screenshots Folder"),
            shortcut: nil,
            checked: nil,
            action: { [weak self] in self?.performAndHide { $0.openScreenshotFolder() } }
        ))
        entries.append(.separator)

        entries.append(.item(
            title: L10n.t("登录时启动", "Launch at Login"),
            shortcut: nil,
            checked: LaunchAtLogin.isEnabled,
            action: { [weak self] in self?.performAndHide { $0.toggleLaunchAtLogin() } }
        ))
        entries.append(.item(
            title: L10n.t("关于 SnapPlain", "About SnapPlain"),
            shortcut: nil,
            checked: nil,
            action: { [weak self] in self?.performAndHide { $0.showAbout() } }
        ))
        entries.append(.separator)

        entries.append(.item(
            title: L10n.t("退出 SnapPlain", "Quit SnapPlain"),
            shortcut: "⌘Q",
            checked: nil,
            action: { [weak self] in self?.performAndHide { $0.quit() } }
        ))

        return entries
    }

    /// 先收起面板，再执行动作（需要的话稍等面板从屏幕消失）。
    private func performAndHide(_ action: (StatusBarController) -> Void) {
        hidePanel()
        action(self)
    }

    // MARK: - 动作

    private func takeScreenshot() {
        scheduleCapture(.screenshot)
    }

    private func recognizeText() {
        scheduleCapture(.ocr)
    }

    private func pastePlainText() {
        PlainPaste.perform()
    }

    /// 从面板点截图 / 识别时，等面板从屏幕上完全消失再抓屏，避免把面板本身截进去。
    private func scheduleCapture(_ mode: CaptureMode) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.capture.startCapture(mode: mode)
        }
    }

    private func openSettings() {
        SettingsWindowController.shared.show()
    }

    private func toggleAutoSave() {
        Preferences.shared.autoSaveScreenshots.toggle()
    }

    private func openScreenshotFolder() {
        let url = Preferences.shared.saveDirectoryURL
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    private func toggleLaunchAtLogin() {
        LaunchAtLogin.toggle()
    }

    private func showAbout() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.4.1"
        let shot = Preferences.shared.combo(for: .screenshot).displayString
        let ocr = Preferences.shared.combo(for: .ocr).displayString
        let paste = Preferences.shared.combo(for: .plainPaste).displayString
        let message = L10n.t(
            "轻量截图 + 文字识别 + 纯文本粘贴的 macOS 菜单栏工具。\n\n\(shot)  框选截图，松手复制到剪贴板\n\(ocr)  框选识别图片文字，复制到剪贴板（本地 Vision，中英文）\n\(paste)  把剪贴板富文本洗成纯文本并直接粘贴（需辅助功能权限）\n\n开源 MIT · github.com/isnotry/SnapPlain",
            "A lightweight macOS menu-bar tool for screenshots, text OCR, and plain-text pasting.\n\n\(shot)  Drag to capture — release to copy to clipboard\n\(ocr)  Drag to OCR on-screen text into clipboard (on-device Vision, Chinese + English)\n\(paste)  Strip clipboard rich text and paste it directly (needs Accessibility)\n\nOpen source MIT · github.com/isnotry/SnapPlain"
        )
        Alerts.show(title: "SnapPlain \(version)", message: message)
    }

    private func quit() {
        NSApp.terminate(nil)
    }
}