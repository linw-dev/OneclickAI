import AppKit
import KeyboardShortcuts

struct ResultKeyboardState: Equatable {
    var focused = false
    var showsHints = false
    var editing = false
    var target: ResultPanelState.Command?

    mutating func resetNavigation() {
        target = nil
        editing = false
        showsHints = false
    }
}

extension ResultPanelState {
    var preferredDockCommand: Command {
        switch dockAction {
        case .copy: .copy
        case .replace: writeCommand(for: .replaceSelection) ?? .copy
        case .append: writeCommand(for: .appendAfterSelection) ?? .copy
        }
    }

    // The first action can be Append or even Close. Never infer intent from
    // button labels, order, or the currently selected workflow preview field.
    private func writeCommand(for mode: AIResultHandlingMode) -> Command? {
        guard let primaryWriteMode, primaryWriteMode != .showFloatingPanel else { return nil }
        return primaryWriteMode == mode ? .primary : .secondary
    }

    var canUseActionButtons: Bool {
        phase == .completed && actionsEnabled && pendingWrite == nil && writeBackOutcome != .unconfirmed
    }

    func keyBinding(for command: Command) -> ResultKeyBinding? {
        if command == .copy { return .copy }
        if command == writeCommand(for: .appendAfterSelection) { return .append }
        if command == writeCommand(for: .replaceSelection) { return .replace }
        return nil
    }

    func isProminent(_ command: Command) -> Bool {
        guard actionLayout == .followMouse, primaryWriteMode != nil else { return command == .primary }
        return command == preferredDockCommand
    }

    var keyboardActions: [Command] {
        var items: [Command] = []
        if canCopy { items.append(.copy) }
        if canUseActionButtons {
            if secondaryButtonTitle != nil { items.append(.secondary) }
            if primaryButtonTitle != nil { items.append(.primary) }
        }
        if showsInlinePromptEditor && pendingWrite == nil { items.append(.submit) }
        if previewField != nil { items.append(.toggleField) }
        if phase == .completed || isLoadingExpanded { items += [.pin, .close] }
        if phase == .loading && actionsEnabled { items.append(.stop) }
        return items
    }

    func beginPrompt() {
        guard showsInlinePromptEditor && pendingWrite == nil else { return }
        keyboard.target = nil
        keyboard.editing = true
    }

    private func step(_ items: [Command], from current: Command?, backwards: Bool) {
        guard !items.isEmpty else { keyboard.target = nil; return }
        let index = current.flatMap { items.firstIndex(of: $0) } ?? (backwards ? 0 : -1)
        keyboard.target = items[(index + (backwards ? -1 : 1) + items.count) % items.count]
    }

    private func browse(backwards: Bool) {
        guard phase == .completed, pendingWrite == nil, let active = activeServiceGroup else { return }
        let options = serviceGroups.filter(\.hasOutput).map { Command.adopt($0.id) }
        guard options.count > 1 else { return }
        let current = keyboard.target.flatMap { options.contains($0) ? $0 : nil }
        step(options, from: current ?? .adopt(active.id), backwards: backwards)
        if case .adopt(let id) = keyboard.target {
            expandedServiceGroupIDs.insert(id)
            scrollTargetGroupID = id
        }
    }

    private func activateSelection() {
        guard let target = keyboard.target else { return }
        keyboard.target = nil
        if case .adopt = target {
            command(target)()
        } else if keyboardActions.contains(target) {
            if target == .submit { beginPrompt() } else { command(target)() }
        }
    }

    // Called only by the key result window. Marked text always belongs to
    // the input method, including Return and Escape during composition.
    func handleKey(
        _ event: NSEvent, inEditor: Bool, hasMarkedText: Bool,
        conflicts: (KeyboardShortcuts.Shortcut) -> Bool = { _ in false }, escape: () -> Void
    ) -> Bool {
        guard event.type == .keyDown, !hasMarkedText,
              let shortcut = KeyboardShortcuts.Shortcut(event: event) else { return false }
        let plain = shortcut.modifiers.isEmpty
        if plain && shortcut.key == .escape {
            if !event.isARepeat {
                if keyboard.editing { keyboard.editing = false } else { escape() }
            }
            return true
        }
        if keyboard.editing || inEditor {
            // Leave native editing, selection and unmodified submission intact.
            return shortcut.key == .return && (!plain || event.isARepeat)
        }

        if shortcut.key == .tab && (plain || shortcut.modifiers == .shift) {
            step(keyboardActions, from: keyboard.target, backwards: !plain)
        } else if plain && shortcut.key == .space, keyboard.target != nil || event.isARepeat {
            if !event.isARepeat { activateSelection() }
        } else if plain && event.charactersIgnoringModifiers == "/" && showsInlinePromptEditor {
            if !event.isARepeat { beginPrompt() }
        } else if shortcut.modifiers == .option && (shortcut.key == .upArrow || shortcut.key == .downArrow),
                  phase == .completed, serviceGroups.count > 1 {
            browse(backwards: shortcut.key == .upArrow)
        } else if let id = ResultKeyBinding.current.first(where: { $0.value == shortcut })?.key,
                  let binding = ResultKeyBinding(rawValue: id), !conflicts(shortcut) {
            if !event.isARepeat {
                keyboard.target = nil
                switch binding {
                case .copy: command(.copy)()
                case .replace, .append:
                    let mode: AIResultHandlingMode = binding == .replace ? .replaceSelection : .appendAfterSelection
                    if let item = writeCommand(for: mode), keyboardActions.contains(item) { command(item)() }
                }
            }
        } else {
            return false
        }
        return true
    }
}

extension ResultPanelModel {
    static func keyboardExample(feedback: @escaping (String) -> Void, close: @escaping () -> Void) -> Self {
        let first = tr("请在会前把更新后的方案发给我，我会核对预算。")
        return Self(
            title: tr("快捷键练习 · 仅本地"), subtitle: "", text: first,
            statusText: tr("结果"), statusSymbol: "keyboard",
            inlinePromptPlaceholder: tr("按 / 试写追问，输入不会发送"),
            onInlinePromptSubmit: { _, _ in feedback(tr("练习 · 已模拟追问，未发送")) },
            primaryWriteMode: .replaceSelection,
            primaryActionTitle: tr("回填替换"), onPrimaryAction: { _ in feedback(tr("练习 · 已模拟替换，原文未变")) },
            secondaryActionTitle: tr("增添"), onSecondaryAction: { _ in feedback(tr("练习 · 已模拟增添，原文未变")) },
            onClose: close, serviceGroups: [
                .init(serviceName: tr("示例 A"), contentText: first, isPrimary: true),
                .init(serviceName: tr("示例 B"), contentText: tr("会前请发我最新方案，预算我来核对。"))
            ]
        )
    }
}
