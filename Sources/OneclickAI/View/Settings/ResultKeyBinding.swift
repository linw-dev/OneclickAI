import AppKit
import KeyboardShortcuts
import SwiftUI

/// Window-local commands. KeyboardShortcuts.setShortcut registers even an
/// unobserved name globally, so only use its value type and store our own map.
@MainActor
enum ResultKeyBinding: String, CaseIterable {
    case copy, replace, append

    typealias Shortcut = KeyboardShortcuts.Shortcut
    static let storageKey = "oneclickai.resultKeyBindings"
    static let defaults = Dictionary(uniqueKeysWithValues: allCases.map { ($0.rawValue, $0.defaultShortcut) })

    fileprivate var defaultShortcut: Shortcut {
        switch self {
        case .copy: Shortcut(.c, modifiers: [.shift, .command])
        case .replace: Shortcut(.return, modifiers: [.option, .command])
        case .append: Shortcut(.return, modifiers: [.shift, .command])
        }
    }

    var title: String {
        switch self {
        case .copy: tr("复制完整结果")
        case .replace: tr("替换原文")
        case .append: tr("增添到原文后")
        }
    }

    var shortcut: Shortcut { Self.current[rawValue] ?? defaultShortcut }

    static func matchesAny(_ shortcut: Shortcut) -> Bool {
        current.values.contains(shortcut)
    }

    static var current: [String: Shortcut] {
        decode(UserDefaults.standard.data(forKey: storageKey))
    }

    // Validate the complete map together. Falling back one action at a time
    // could leave a former Copy key bound to both Copy and Replace.
    static func decode(_ data: Data?) -> [String: Shortcut] {
        guard let data, let map = try? JSONDecoder().decode([String: Shortcut].self, from: data),
              map.keys == defaults.keys, Set(map.values).count == map.count,
              map.values.allSatisfy({ isAllowed($0) }) else { return defaults }
        return map
    }

    static func isAllowed(_ candidate: Shortcut) -> Bool {
        let flags = candidate.modifiers
        guard let key = candidate.key, (0..<128).contains(key.rawValue),
              !flags.isDisjoint(with: [.command, .control]), !flags.contains(.function),
              candidate == Shortcut(key, modifiers: flags) else { return false }
        switch key {
        case .escape, .tab, .space, .slash, .upArrow, .downArrow, .leftArrow, .rightArrow,
             .delete, .deleteForward, .home, .end, .pageUp, .pageDown,
             .command, .control, .option, .shift, .capsLock, .function,
             .rightCommand, .rightControl, .rightOption, .rightShift:
            return false
        case .a, .c, .v, .x, .z, .q, .h, .m, .w, .f, .g, .s, .o, .n, .p, .one, .two,
             .comma, .period, .backtick:
            if flags == .command { return false }
        default:
            break
        }
        if flags == [.shift, .command], [KeyboardShortcuts.Key.z, .v, .w, .q, .g].contains(key) { return false }
        return !(flags == [.option, .command, .shift] && key == .v)
    }

    func conflict(
        with candidate: Shortcut, in map: [String: Shortcut], global: (Shortcut) -> Bool
    ) -> String? {
        if !Self.isAllowed(candidate) {
            return tr("请使用包含 ⌘ 或 ⌃ 的组合键，避开系统编辑和导航快捷键。")
        }
        if map.contains(where: { $0.key != rawValue && $0.value == candidate }) {
            return tr("此快捷键已被其他结果操作使用。")
        }
        if global(candidate) { return tr("此快捷键已被全局或应用规则占用。") }
        return nil
    }
}

struct ResultKeyBindingRows: View {
    @ObservedObject private var manager = HotkeyManager.shared
    @AppStorage(ResultKeyBinding.storageKey) private var data = Data()
    @ViewState private var recording: ResultKeyBinding?
    @ViewState private var monitor: Any?
    @ViewState private var warning: String?

    var body: some View {
        let map = ResultKeyBinding.decode(data)
        let globalShortcuts = manager.configuredGlobalKeys
        VStack(alignment: .leading, spacing: 8) {
            ForEach(ResultKeyBinding.allCases, id: \.self) { action in
                let shortcut = map[action.rawValue] ?? action.defaultShortcut
                HStack {
                    Text(action.title)
                    Spacer()
                    if globalShortcuts.contains(shortcut) {
                        let message = tr("此快捷键已被全局或应用规则占用。")
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                            .accessibilityLabel(message).help(message)
                    }
                    Button { record(action) } label: {
                        Text(recording == action ? tr("按下组合键…") : shortcut.description)
                            .frame(minWidth: 116)
                    }
                    .accessibilityLabel(action.title)
                    .accessibilityValue(recording == action ? tr("按下组合键…") : shortcut.description)
                    .help(tr("录制快捷键"))
                }
            }
            Text(tr("这三个快捷键仅在结果窗口聚焦时生效。录制时按 Esc 取消。"))
                .font(.system(size: 12))
                .foregroundStyle(Color.settingsMuted)
            if let warning { Text(warning).font(.system(size: 12)).foregroundStyle(.orange) }
            Button(tr("恢复默认快捷键")) {
                stop()
                warning = nil
                if !manager.configuredGlobalKeys.isDisjoint(with: ResultKeyBinding.defaults.values) {
                    warning = tr("此快捷键已被全局或应用规则占用。")
                    return
                }
                data = Data()
                manager.refreshResultFocusShortcut()
            }
            .disabled(map == ResultKeyBinding.defaults)
        }
        .onDisappear { stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func record(_ action: ResultKeyBinding) {
        stop()
        warning = nil
        guard let window = NSApp.keyWindow else { return }
        // Only capture the next key in this window. Temporarily release our
        // Carbon shortcuts so an existing assignment can be reported safely.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak window] event in
            guard let window, window.isKeyWindow, event.window === window, event.type == .keyDown else {
                stop()
                return event
            }
            guard !event.isARepeat else { return nil }
            stop()
            guard let candidate = KeyboardShortcuts.Shortcut(event: event) else { return event }
            if candidate.key == .escape { return nil }
            if candidate.key == .tab { return event }
            var map = ResultKeyBinding.decode(data)
            warning = action.conflict(with: candidate, in: map, global: { manager.conflictsWithGlobalShortcut($0) })
            if warning == nil {
                map[action.rawValue] = candidate
                if let encoded = try? JSONEncoder().encode(map) {
                    data = encoded
                    manager.refreshResultFocusShortcut()
                }
            }
            return nil
        }
        guard monitor != nil else { return }
        recording = action
        HotkeyManager.shared.setRecordingResultAction(true)
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        recording = nil
        HotkeyManager.shared.setRecordingResultAction(false)
    }
}
