import AppKit
import KeyboardShortcuts

/// Carbon registers a key combination once, even if several names refer to it.
/// Existing shortcuts (including app-specific rules) have priority over focus.
struct ResultFocusBinding: Equatable {
    typealias Shortcut = KeyboardShortcuts.Shortcut

    enum Conflict: Equatable {
        case assignedRule, panelAction

        var message: String {
            switch self {
            case .assignedRule:
                tr("该组合键已用于 Agent 或工作流。请为聚焦结果选择其他快捷键。")
            case .panelAction:
                tr("该组合键已用于结果窗口操作，请改用其他快捷键。")
            }
        }
    }

    let shortcut: Shortcut?
    let conflict: Conflict?

    var availableShortcut: Shortcut? { conflict == nil ? shortcut : nil }

    init(_ shortcut: Shortcut? = nil, assigned: Set<Shortcut> = [], matchesAction: Bool = false) {
        self.shortcut = shortcut
        if let shortcut, assigned.contains(shortcut) {
            conflict = .assignedRule
        } else if let shortcut, matchesAction || Self.fixedPanelKeys.contains(shortcut) {
            conflict = .panelAction
        } else {
            conflict = nil
        }
    }

    /// Never disable a combination that belongs to another rule.
    func needsRegistration(panelVisible: Bool) -> Bool {
        conflict == .assignedRule || panelVisible && availableShortcut != nil
    }

    static let fixedPanelKeys: Set<Shortcut> = [
        .init(.c, modifiers: .command),
        .init(.upArrow, modifiers: .option),
        .init(.downArrow, modifiers: .option)
    ]
}
