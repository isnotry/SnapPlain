import AppKit

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow!
    private let contentWidth: CGFloat = 560

    private override init() {
        super.init()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: contentWidth, height: 440),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        // Swift ARC 下要关掉 isReleasedWhenClosed，否则关窗会过度释放
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = false
        window.center()
        window.delegate = self
        rebuildContent()
    }

    func show() {
        rebuildContent()
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: - 内容

    private func rebuildContent() {
        window.title = L10n.t("SnapPlain 设置", "SnapPlain Settings")
        let root = NSView(frame: NSRect(x: 0, y: 0, width: contentWidth, height: 440))
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)

        let footer = NSButton(title: L10n.t("完成", "Done"), target: self, action: #selector(closeWindow))
        footer.bezelStyle = .rounded
        footer.keyEquivalent = "\r"
        footer.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(footer)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: footer.topAnchor, constant: -14),
            footer.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            footer.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18)
        ])

        // MARK: 快捷键
        stack.addArrangedSubview(sectionTitle(L10n.t("快捷键", "Hotkeys")))

        for (index, action) in HotKeyAction.allCases.enumerated() {
            let title = makeLabel(action.title, width: 140)
            let recorder = HotKeyRecorderView(combo: Preferences.shared.combo(for: action))
            recorder.translatesAutoresizingMaskIntoConstraints = false
            recorder.widthAnchor.constraint(equalToConstant: 150).isActive = true
            recorder.heightAnchor.constraint(equalToConstant: 26).isActive = true
            recorder.onCommit = { [weak self] combo in
                self?.commit(combo, for: action, recorder: recorder)
            }

            let reset = NSButton(title: L10n.t("重置", "Reset"), target: self, action: #selector(resetHotKey(_:)))
            reset.bezelStyle = .rounded
            reset.tag = index
            reset.isEnabled = !Preferences.shared.isDefaultCombo(for: action)

            let row = makeRow([title, recorder, reset])
            stack.addArrangedSubview(row)
        }

        let hint = makeHint(L10n.t(
            "点快捷键框后按下新组合键（需包含 ⌃ / ⌥ / ⌘），Esc 取消录制。",
            "Click a key box and press a new combo (must include ⌃ / ⌥ / ⌘). Esc cancels."
        ))
        stack.addArrangedSubview(hint)

        stack.setCustomSpacing(18, after: hint)

        // MARK: 截图
        stack.addArrangedSubview(sectionTitle(L10n.t("截图", "Screenshots")))

        let autoSave = NSButton(
            checkboxWithTitle: L10n.t("截图后自动存盘", "Auto-save screenshots"),
            target: self,
            action: #selector(toggleAutoSave(_:))
        )
        autoSave.state = Preferences.shared.autoSaveScreenshots ? .on : .off
        stack.addArrangedSubview(autoSave)

        let folderLabel = makeLabel(L10n.t("保存文件夹", "Save folder"), width: 140)
        let pathField = NSTextField(labelWithString: (Preferences.shared.saveDirectoryURL.path as NSString).abbreviatingWithTildeInPath)
        pathField.font = .systemFont(ofSize: 12)
        pathField.textColor = .secondaryLabelColor
        pathField.lineBreakMode = .byTruncatingMiddle
        pathField.maximumNumberOfLines = 1
        pathField.toolTip = Preferences.shared.saveDirectoryURL.path
        pathField.translatesAutoresizingMaskIntoConstraints = false
        pathField.widthAnchor.constraint(equalToConstant: 160).isActive = true

        let changeButton = NSButton(title: L10n.t("更改…", "Change…"), target: self, action: #selector(changeFolder))
        changeButton.bezelStyle = .rounded
        let openButton = NSButton(title: L10n.t("打开", "Open"), target: self, action: #selector(openFolder))
        openButton.bezelStyle = .rounded

        stack.addArrangedSubview(makeRow([folderLabel, pathField, changeButton, openButton]))

        let customFolder = Preferences.shared.saveDirectoryURL.path != Preferences.shared.defaultSaveDirectoryURL.path
        let resetFolder = NSButton(
            title: L10n.t("恢复默认保存位置", "Reset to default folder"),
            target: self,
            action: #selector(resetFolder)
        )
        resetFolder.bezelStyle = .rounded
        resetFolder.isEnabled = customFolder
        stack.addArrangedSubview(indent(resetFolder, by: 148))

        stack.setCustomSpacing(18, after: stack.arrangedSubviews.last!)

        // MARK: 通用
        stack.addArrangedSubview(sectionTitle(L10n.t("通用", "General")))

        let languageLabel = makeLabel(L10n.t("界面语言", "Language"), width: 140)
        let languagePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        languagePopup.addItems(withTitles: [
            L10n.t("跟随系统", "Follow System"),
            "简体中文",
            "English"
        ])
        let currentLanguage = Preferences.shared.appLanguage
        switch currentLanguage {
        case .system: languagePopup.selectItem(at: 0)
        case .zhHans: languagePopup.selectItem(at: 1)
        case .en: languagePopup.selectItem(at: 2)
        }
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged(_:))
        languagePopup.translatesAutoresizingMaskIntoConstraints = false
        languagePopup.widthAnchor.constraint(equalToConstant: 150).isActive = true
        stack.addArrangedSubview(makeRow([languageLabel, languagePopup]))

        let launch = NSButton(
            checkboxWithTitle: L10n.t("登录时启动", "Launch at Login"),
            target: self,
            action: #selector(toggleLaunchAtLogin(_:))
        )
        launch.state = LaunchAtLogin.isEnabled ? .on : .off
        stack.addArrangedSubview(launch)

        window.contentView = root
    }

    // MARK: - 控件工厂

    private func sectionTitle(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .labelColor
        return label
    }

    private func makeLabel(_ text: String, width: CGFloat? = nil) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13)
        label.lineBreakMode = .byTruncatingTail
        if let width {
            label.translatesAutoresizingMaskIntoConstraints = false
            label.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
        return label
    }

    private func makeHint(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byWordWrapping
        label.maximumNumberOfLines = 2
        label.preferredMaxLayoutWidth = contentWidth - 48
        return label
    }

    private func makeRow(_ views: [NSView]) -> NSStackView {
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    private func indent(_ view: NSView, by points: CGFloat) -> NSView {
        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.widthAnchor.constraint(equalToConstant: points).isActive = true
        let row = NSStackView(views: [spacer, view])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    // MARK: - 动作

    private func commit(_ combo: HotKeyCombo, for action: HotKeyAction, recorder: HotKeyRecorderView) {
        do {
            try HotKeyManager.shared.setCombo(combo, for: action)
            rebuildContent()
        } catch HotKeyUpdateError.duplicate(let other) {
            Alerts.show(
                title: L10n.t("快捷键冲突", "Hotkey Conflict"),
                message: L10n.t(
                    "\(combo.displayString) 已经被「\(other.title)」占用，请换一个组合。",
                    "\(combo.displayString) is already used by \(other.title). Pick another combo."
                )
            )
            rebuildContent()
        } catch {
            Alerts.show(
                title: L10n.t("快捷键不可用", "Hotkey Unavailable"),
                message: L10n.t(
                    "\(combo.displayString) 注册失败，可能已被其他应用或系统占用，请换一个组合。",
                    "Could not register \(combo.displayString) — it may be taken by another app or the system. Pick another combo."
                )
            )
            rebuildContent()
        }
    }

    @objc private func resetHotKey(_ sender: NSButton) {
        let actions = HotKeyAction.allCases
        guard sender.tag >= 0, sender.tag < actions.count else { return }
        do {
            try HotKeyManager.shared.resetToDefault(actions[sender.tag])
        } catch {
            Alerts.show(
                title: L10n.t("恢复默认快捷键失败", "Couldn't Reset Hotkey"),
                message: L10n.t("默认组合可能被其他应用占用。", "The default combo may be taken by another app.")
            )
        }
        rebuildContent()
    }

    @objc private func toggleAutoSave(_ sender: NSButton) {
        Preferences.shared.autoSaveScreenshots = sender.state == .on
    }

    @objc private func changeFolder() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = Preferences.shared.saveDirectoryURL
        panel.prompt = L10n.t("选择", "Choose")
        panel.message = L10n.t("选择截图保存文件夹", "Choose a folder for saved screenshots")
        if panel.runModal() == .OK, let url = panel.url {
            Preferences.shared.saveDirectoryURL = url
            rebuildContent()
        }
    }

    @objc private func resetFolder() {
        Preferences.shared.resetSaveDirectory()
        rebuildContent()
    }

    @objc private func openFolder() {
        let url = Preferences.shared.saveDirectoryURL
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    @objc private func languageChanged(_ sender: NSPopUpButton) {
        switch sender.indexOfSelectedItem {
        case 1: Preferences.shared.appLanguage = .zhHans
        case 2: Preferences.shared.appLanguage = .en
        default: Preferences.shared.appLanguage = .system
        }
        NotificationCenter.default.post(name: .snapPlainLanguageChanged, object: nil)
        rebuildContent()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSButton) {
        LaunchAtLogin.toggle()
        rebuildContent()
    }

    @objc private func closeWindow() {
        window.orderOut(nil)
    }
}