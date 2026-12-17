import Foundation

final class Preferences {
    static let shared = Preferences()

    private let defaults = UserDefaults.standard
    private enum Key {
        static let autoSave = "autoSaveScreenshots"
        static let saveDirectory = "saveDirectory"
    }

    private init() {}

    var autoSaveScreenshots: Bool {
        get { defaults.bool(forKey: Key.autoSave) }
        set { defaults.set(newValue, forKey: Key.autoSave) }
    }

    var saveDirectoryURL: URL {
        get {
            if let path = defaults.string(forKey: Key.saveDirectory), !path.isEmpty {
                return URL(fileURLWithPath: path, isDirectory: true)
            }
            let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Pictures", isDirectory: true)
            return pictures.appendingPathComponent("SnapPlain", isDirectory: true)
        }
        set { defaults.set(newValue.path, forKey: Key.saveDirectory) }
    }
}