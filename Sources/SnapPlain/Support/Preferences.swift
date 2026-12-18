import Foundation

final class Preferences {
    static let shared = Preferences()

    private let defaults = UserDefaults.standard
    private enum Key {
        static let autoSave = "autoSaveScreenshots"
        static let saveDirectory = "saveDirectory"
        static let language = "appLanguage"
        static func hotKey(_ action: HotKeyAction) -> String { "hotkey.\(action.rawValue)" }
    }

    private init() {}

    var autoSaveScreenshots: Bool {
        get { defaults.bool(forKey: Key.autoSave) }
        set { defaults.set(newValue, forKey: Key.autoSave) }
    }

    var defaultSaveDirectoryURL: URL {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Pictures", isDirectory: true)
        return pictures.appendingPathComponent("SnapPlain", isDirectory: true)
    }

    var saveDirectoryURL: URL {
        get {
            if let path = defaults.string(forKey: Key.saveDirectory), !path.isEmpty {
                return URL(fileURLWithPath: path, isDirectory: true)
            }
            return defaultSaveDirectoryURL
        }
        set { defaults.set(newValue.path, forKey: Key.saveDirectory) }
    }

    func resetSaveDirectory() {
        defaults.removeObject(forKey: Key.saveDirectory)
    }

    // MARK: - 语言

    var appLanguage: AppLanguage {
        get {
            if let raw = defaults.string(forKey: Key.language), let lang = AppLanguage(rawValue: raw) {
                return lang
            }
            return .system
        }
        set { defaults.set(newValue.rawValue, forKey: Key.language) }
    }

    // MARK: - 快捷键

    func combo(for action: HotKeyAction) -> HotKeyCombo {
        let raw = Key.hotKey(action)
        if let code = defaults.object(forKey: raw + ".keyCode") as? NSNumber,
           let mods = defaults.object(forKey: raw + ".modifiers") as? NSNumber {
            return HotKeyCombo(keyCode: code.uint32Value, modifiers: mods.uint32Value)
        }
        return action.defaultCombo
    }

    func setCombo(_ combo: HotKeyCombo, for action: HotKeyAction) {
        let raw = Key.hotKey(action)
        defaults.set(NSNumber(value: combo.keyCode), forKey: raw + ".keyCode")
        defaults.set(NSNumber(value: combo.modifiers), forKey: raw + ".modifiers")
    }

    /// 当前组合是否还是默认值（用来决定「重置」按钮是否可用）。
    func isDefaultCombo(for action: HotKeyAction) -> Bool {
        combo(for: action) == action.defaultCombo
    }
}