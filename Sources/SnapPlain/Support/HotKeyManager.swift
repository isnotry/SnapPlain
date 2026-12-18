import Foundation

enum HotKeyUpdateError: Error {
    case duplicate(action: HotKeyAction)
    case occupied
}

/// 统一管理三个全局热键：从偏好读取组合、注册/注销、冲突校验与回滚。
@MainActor
final class HotKeyManager {
    static let shared = HotKeyManager()

    private var handlers: [HotKeyAction: () -> Void] = [:]
    private(set) var failedActions: Set<HotKeyAction> = []

    private init() {}

    var allRegistered: Bool { failedActions.isEmpty }

    func setHandlers(
        screenshot: @escaping () -> Void,
        ocr: @escaping () -> Void,
        plainPaste: @escaping () -> Void
    ) {
        handlers[.screenshot] = screenshot
        handlers[.ocr] = ocr
        handlers[.plainPaste] = plainPaste
    }

    /// 按当前偏好重新注册全部热键；返回是否全部成功。
    @discardableResult
    func applyAll() -> Bool {
        GlobalHotKeyCenter.shared.unregisterAll()
        failedActions.removeAll()

        for action in HotKeyAction.allCases {
            let combo = Preferences.shared.combo(for: action)
            let ok = GlobalHotKeyCenter.shared.register(
                keyCode: combo.keyCode,
                modifiers: combo.modifiers
            ) { [weak self] in
                self?.handlers[action]?()
            }
            if !ok {
                failedActions.insert(action)
            }
        }
        NotificationCenter.default.post(name: .snapPlainHotKeysChanged, object: nil)
        return failedActions.isEmpty
    }

    /// 修改某个功能的热键：先查重复，再试注册，失败就回滚到旧组合。
    func setCombo(_ combo: HotKeyCombo, for action: HotKeyAction) throws {
        if let other = HotKeyAction.allCases.first(where: { $0 != action && Preferences.shared.combo(for: $0) == combo }) {
            throw HotKeyUpdateError.duplicate(action: other)
        }

        let previous = Preferences.shared.combo(for: action)
        Preferences.shared.setCombo(combo, for: action)
        if applyAll() {
            return
        }
        Preferences.shared.setCombo(previous, for: action)
        _ = applyAll()
        throw HotKeyUpdateError.occupied
    }

    func resetToDefault(_ action: HotKeyAction) throws {
        try setCombo(action.defaultCombo, for: action)
    }
}