import AppKit
import Carbon.HIToolbox
import KeyboardShortcuts

/// A saved trigger or result shortcut always wins over a new palette default.
/// Carbon registers the combination, not each name that refers to it.
struct ActionPaletteShortcutBinding: Equatable {
    typealias Shortcut = KeyboardShortcuts.Shortcut
    static let suggested = Shortcut(.space, modifiers: [.control, .shift])

    enum Conflict: Equatable {
        case rule, focus, result, reserved, system

        var message: String {
            switch self {
            case .rule: tr("此快捷键已被全局或应用规则占用。")
            case .focus: tr("该组合键已用于聚焦结果，请改用其他快捷键。")
            case .result: tr("该组合键已用于结果窗口操作，请改用其他快捷键。")
            case .reserved: tr("请避开文字编辑和面板操作键，选择其他组合键。")
            case .system: tr("系统正在使用这个快捷键，请为动作面板另选组合键。")
            }
        }
    }

    let shortcut: Shortcut?
    let conflict: Conflict?

    init(_ shortcut: Shortcut? = nil, assigned: Set<Shortcut> = [], focus: Shortcut? = nil,
         matchesResult: Bool = false, systemReserved: Bool = false) {
        self.shortcut = shortcut
        guard let shortcut else { conflict = nil; return }
        if assigned.contains(shortcut) {
            conflict = .rule
        } else if focus == shortcut {
            conflict = .focus
        } else if matchesResult || ResultFocusBinding.fixedPanelKeys.contains(shortcut) {
            conflict = .result
        } else if systemReserved {
            conflict = .system
        } else if shortcut.modifiers == .command ||
                    shortcut.modifiers.isDisjoint(with: [.command, .control, .option]) {
            // Includes ⌘1…9, ⌘T, ⌘I, ⌘F, ⌘Return and standard editing shortcuts.
            conflict = .reserved
        } else {
            conflict = nil
        }
    }

    var availableShortcut: Shortcut? { conflict == nil ? shortcut : nil }

    /// Existing global rules and the result window control their own registration.
    var sharesRegistration: Bool { conflict == .rule || conflict == .focus }

    /// The recorder checks system shortcuts, but the initial default bypasses it.
    static func systemUsesSuggestedShortcut() -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
              let entries = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return entries.contains { item in
            guard item[kHISymbolicHotKeyEnabled] as? Bool == true,
                  let key = item[kHISymbolicHotKeyCode] as? Int,
                  let modifiers = item[kHISymbolicHotKeyModifiers] as? Int else { return false }
            return Shortcut(carbonKeyCode: key, carbonModifiers: modifiers) == suggested
        }
    }
}

/// Re-enabling Carbon after recording can produce a key-up with no matching
/// key-down. Only dispatch a press that started and ended with the same binding.
struct ActionPaletteKeyPress {
    private var pending: KeyboardShortcuts.Shortcut?

    mutating func begin(_ binding: ActionPaletteShortcutBinding) {
        pending = binding.availableShortcut
    }

    mutating func cancel() { pending = nil }

    mutating func finish(_ binding: ActionPaletteShortcutBinding) -> Bool {
        defer { cancel() }
        return pending != nil && pending == binding.availableShortcut
    }
}
