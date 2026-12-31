import Foundation

extension KeyedDecodingContainer {
    /// Older preferences may predate a field. An explicit null in a required
    /// request setting is damage, and must not silently change the request.
    func decode<T: Decodable>(_ key: Key, defaultIfMissing fallback: @autoclosure () -> T) throws -> T {
        contains(key) ? try decode(T.self, forKey: key) : fallback()
    }
}

enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case actions
    case general
    case services
    case agents
    case workflows
    case applications
    case history

    var id: String { rawValue }
}

enum ShortcutMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case fnKey
    case keyboardShortcut

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fnKey:
            return tr("Fn 单键")
        case .keyboardShortcut:
            return tr("自定义快捷键")
        }
    }
}

enum AppShortcutOption: String, CaseIterable, Codable, Identifiable, Sendable {
    case followGlobal
    case fnKey
    case keyboardShortcut

    var id: String { rawValue }

    var resolvedMode: ShortcutMode? {
        switch self {
        case .followGlobal:
            return nil
        case .fnKey:
            return .fnKey
        case .keyboardShortcut:
            return .keyboardShortcut
        }
    }

    func title(globalDescription: String) -> String {
        switch self {
        case .followGlobal:
            return tr("跟随全局主触发（当前：\(globalDescription)）")
        case .fnKey:
            return ShortcutMode.fnKey.displayName
        case .keyboardShortcut:
            return ShortcutMode.keyboardShortcut.displayName
        }
    }
}

enum AutoSelectionMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case disabled
    case currentLine
    case currentParagraph

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .disabled:
            return tr("不自动选择")
        case .currentLine:
            return tr("当前行")
        case .currentParagraph:
            return tr("当前段落")
        }
    }
}

enum AIResultHandlingMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case replaceSelection
    case appendAfterSelection
    case copyResult
    case showFloatingPanel

    var id: String { rawValue }

    var manualActions: (primary: Self, secondary: Self) {
        self == .appendAfterSelection
            ? (.appendAfterSelection, .replaceSelection)
            : (.replaceSelection, .appendAfterSelection)
    }

    var displayName: String {
        switch self {
        case .replaceSelection:
            return tr("回填替换")
        case .appendAfterSelection:
            return tr("增添到原文后")
        case .copyResult:
            return tr("复制到剪贴板")
        case .showFloatingPanel:
            return tr("仅浮窗显示")
        }
    }
}

enum ResultWindowPositionMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case mouseRight
    case inputCursorRight
    case nearMouse
    case screenRight
    case screenCenter
    case rememberLast

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .mouseRight:
            return tr("鼠标右侧")
        case .inputCursorRight:
            return tr("输入光标右侧")
        case .nearMouse:
            return tr("鼠标附近")
        case .screenRight:
            return tr("屏幕右侧")
        case .screenCenter:
            return tr("屏幕中央")
        case .rememberLast:
            return tr("记住上次位置")
        }
    }
}

enum ResultWindowMaxHeightOption: Int, CaseIterable, Codable, Identifiable, Sendable {
    case percent50 = 50
    case percent60 = 60
    case percent70 = 70
    case percent80 = 80
    case percent90 = 90
    case percent100 = 100

    var id: Int { rawValue }

    var displayName: String {
        tr("\(rawValue)% 屏幕高度")
    }

    var ratio: CGFloat {
        CGFloat(rawValue) / 100
    }
}

enum ResultDockAction: String, Codable, CaseIterable, Sendable {
    case copy, append, replace

    var title: String {
        switch self {
        case .copy: tr("复制")
        case .append: tr("增添到原文后")
        case .replace: tr("替换原文")
        }
    }
}

enum ResultWindowActionLayout: String, CaseIterable, Codable, Identifiable, Sendable {
    case bottomBar
    case leadingRail
    case followMouse

    var id: String { rawValue }

    var usesSideRail: Bool {
        switch self {
        case .bottomBar:
            return false
        case .leadingRail, .followMouse:
            return true
        }
    }

    var displayName: String {
        switch self {
        case .bottomBar:
            return tr("底部横排")
        case .leadingRail:
            return tr("左侧竖排")
        case .followMouse:
            return tr("智能停靠")
        }
    }

    var descriptionText: String {
        switch self {
        case .bottomBar:
            return tr("复制 / 回填 / 增添按钮保留在窗口底部，适合常规阅读后操作。")
        case .leadingRail:
            return tr("将操作按钮固定在窗口左侧并竖向排列，鼠标更容易快速命中。")
        case .followMouse:
            return tr("按唤起时的指针位置选择最近的一边。生成和追问时保持停靠位置。")
        }
    }
}

enum StatusMenuTrendRange: String, CaseIterable, Codable, Identifiable, Sendable {
    case days7
    case days30

    var id: String { rawValue }

    var dayCount: Int {
        switch self {
        case .days7:
            return 7
        case .days30:
            return 30
        }
    }

    var title: String {
        switch self {
        case .days7:
            return tr("过去 7 天")
        case .days30:
            return tr("过去 30 天")
        }
    }

    var shortTitle: String {
        switch self {
        case .days7:
            return tr("7 天")
        case .days30:
            return tr("30 天")
        }
    }
}

enum StatusMenuChartStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case line
    case bar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .line:
            return tr("折线")
        case .bar:
            return tr("柱状")
        }
    }
}

enum StatusMenuTrendMetric: String, CaseIterable, Codable, Identifiable, Sendable {
    case invocations
    case autoApplied
    case activeAgents

    var id: String { rawValue }

    var title: String {
        switch self {
        case .invocations:
            return tr("调用")
        case .autoApplied:
            return tr("写回")
        case .activeAgents:
            return "Agent"
        }
    }
}

enum AutoSelectionAppOption: String, CaseIterable, Identifiable, Sendable {
    case followGlobal
    case disabled
    case currentLine
    case currentParagraph

    var id: String { rawValue }

    var resolvedMode: AutoSelectionMode? {
        switch self {
        case .followGlobal:
            return nil
        case .disabled:
            return .disabled
        case .currentLine:
            return .currentLine
        case .currentParagraph:
            return .currentParagraph
        }
    }

    func title(globalMode: AutoSelectionMode) -> String {
        switch self {
        case .followGlobal:
            return tr("跟随全局（当前：\(globalMode.displayName)）")
        case .disabled:
            return AutoSelectionMode.disabled.displayName
        case .currentLine:
            return AutoSelectionMode.currentLine.displayName
        case .currentParagraph:
            return AutoSelectionMode.currentParagraph.displayName
        }
    }
}

enum AIResultHandlingAppOption: String, CaseIterable, Identifiable, Sendable {
    case followGlobal
    case replaceSelection
    case appendAfterSelection
    case copyResult
    case showFloatingPanel

    var id: String { rawValue }

    var resolvedMode: AIResultHandlingMode? {
        switch self {
        case .followGlobal:
            return nil
        case .replaceSelection:
            return .replaceSelection
        case .appendAfterSelection:
            return .appendAfterSelection
        case .copyResult:
            return .copyResult
        case .showFloatingPanel:
            return .showFloatingPanel
        }
    }

    func title(globalMode: AIResultHandlingMode) -> String {
        switch self {
        case .followGlobal:
            return tr("跟随全局（当前：\(globalMode.displayName)）")
        case .replaceSelection:
            return AIResultHandlingMode.replaceSelection.displayName
        case .appendAfterSelection:
            return AIResultHandlingMode.appendAfterSelection.displayName
        case .copyResult:
            return AIResultHandlingMode.copyResult.displayName
        case .showFloatingPanel:
            return AIResultHandlingMode.showFloatingPanel.displayName
        }
    }
}

enum AppearancePreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }
}
