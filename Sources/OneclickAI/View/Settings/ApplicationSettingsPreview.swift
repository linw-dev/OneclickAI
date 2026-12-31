import AppKit
import SwiftUI

enum ApplicationSamplePane: CaseIterable {
    case source, menu, result
    var title: String {
        switch self {
        case .source: tr("原文")
        case .menu: tr("菜单栏")
        case .result: tr("结果窗口")
        }
    }
}

/// A one-off menu choice is not a preference. Edits only affect the displayed
/// example. There is intentionally no API, AX, event tap or pasteboard here.
struct ApplicationRehearsal: Equatable {
    var pane: ApplicationSamplePane = .result
    private(set) var temporaryAgentID: UUID?
    private(set) var edit: ResultDockAction?
    private(set) var restored = false
    private(set) var copied = false
    private(set) var leading = false

    mutating func select(_ pane: ApplicationSamplePane) {
        if pane == .menu { self = .init(pane: .menu) }
        else { self.pane = pane }
    }

    mutating func run(agentID: UUID? = nil, leading: Bool = false) {
        self = .init(temporaryAgentID: agentID, leading: leading)
    }

    mutating func perform(_ action: ResultDockAction) {
        copied = action == .copy
        if !copied { edit = action }
    }

    mutating func finishCopyFeedback() { copied = false }

    mutating func undo() {
        edit = nil
        copied = false
        restored = true
    }

    func effect(default mode: AIResultHandlingMode) -> AIResultHandlingMode {
        guard pane == .result, !restored else { return .showFloatingPanel }
        switch edit {
        case .append: return .appendAfterSelection
        case .replace: return .replaceSelection
        case nil, .copy: return mode
        }
    }
}

struct ApplicationSettingsPreview: View {
    let application: KnownApplicationPreset
    let icon: NSImage?
    let runNumber: Int
    @EnvironmentObject private var agents: AIAgentManager
    @EnvironmentObject private var services: AIServiceRegistry
    @EnvironmentObject private var workflows: CustomWorkflowManager
    @EnvironmentObject private var hotkeys: HotkeyManager
    @EnvironmentObject private var results: ResultHandlingManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var layout = ResultWindowActionLayout.followMouse.rawValue
    @ViewState private var rehearsal: ApplicationRehearsal
    @ViewState private var didRun = false

    init(application: KnownApplicationPreset, icon: NSImage? = nil, runNumber: Int = 0,
         initialPane: ApplicationSamplePane = .result) {
        self.application = application
        self.icon = icon
        self.runNumber = runNumber
        _rehearsal = ViewState(initialValue: ApplicationRehearsal(pane: initialPane))
    }

    private var preferred: AIAgent? {
        StatusCommandCatalog.menuAgent(for: application.routeTarget, agents: agents.agents, hotkeys: hotkeys)
    }

    private var mode: AIResultHandlingMode { results.mode(for: application.routeTarget) }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 510
            VStack(spacing: compact ? 8 : 14) {
                tabs
                Group {
                    if rehearsal.pane == .menu {
                        menu
                    } else {
                        sample(width: proxy.size.width, compact: compact)
                            .id(runNumber)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Label(didRun ? tr("试运行完成，未发送请求") : tr("本地示例，不读取选区、不发送请求"),
                      systemImage: didRun ? "checkmark" : "lock")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .padding(.vertical, 6).padding(.horizontal, 12)
                    .background(.regularMaterial, in: Capsule())
            }
            .padding(.vertical, compact ? 13 : 20)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background { FusionWallpaper() }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: rehearsal.pane)
        .onChange(of: preferred?.id) { _ in rehearsal.run() }
        .onChange(of: results.option(for: application)) { _ in rehearsal.run() }
        .onChange(of: mode) { _ in rehearsal.run() }
        .onChange(of: layout) { _ in rehearsal.run() }
        .task(id: rehearsal.copied) {
            guard rehearsal.copied else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled { rehearsal.finishCopyFeedback() }
        }
        .task(id: runNumber) {
            guard runNumber > 0 else { return }
            rehearsal.run()
            didRun = true
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled { didRun = false }
        }
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(ApplicationSamplePane.allCases, id: \.self) { item in
                let selected = item == rehearsal.pane
                Button {
                    rehearsal.select(item)
                } label: {
                    Text(item.title)
                        .font(.system(size: 13, weight: selected ? .semibold : .medium))
                        .lineLimit(1).frame(minWidth: 74, minHeight: 28)
                        .padding(.horizontal, 6)
                        .background(selected ? Color.settingsSurface : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.thinMaterial, in: Capsule())
        .background(Color.primary.opacity(0.11), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.45)))
        .shadow(color: .black.opacity(0.07), radius: 6, y: 2)
    }

    private func sample(width: CGFloat, compact: Bool) -> some View {
        let agent = agents.agents.first { $0.id == rehearsal.temporaryAgentID } ?? preferred
        let mode = agent?.outputMode ?? self.mode
        let route = ApplicationRoute(agent: agent, services: services.enabledServices, mode: mode,
                                     compare: false, maximumConcurrent: 1)
        let model = (route.firstUsable ?? route.targets.first)?.model
        return ApplicationSampleDocument(
            application: application, icon: icon, agent: agent, model: model, mode: mode,
            layout: ResultWindowActionLayout(rawValue: layout) ?? .followMouse,
            compact: compact, width: min(490, width * 0.89),
            temporary: agent?.id != preferred?.id, rehearsal: $rehearsal
        )
    }

    private var menu: some View {
        let catalog = StatusCommandCatalog(
            agents: agents.agents, services: services.enabledServices, workflows: workflows.workflows,
            selectedAgentID: preferred?.id, agentsDamaged: agents.isDamaged, workflowsBlocked: workflows.blockingIssue != nil
        )
        return MenuExampleView(catalog: catalog, application: application.displayName,
                               mode: mode == .showFloatingPanel ? tr("仅预览") : mode.displayName) { id in
            rehearsal.run(agentID: id)
        }
        // Refresh the menu's immutable snapshot only when its visible data changes.
        // Resizing or changing focus should preserve the query and highlighted row.
        .id(catalog.commands.map(MenuExampleKey.init))
    }
}

private struct MenuExampleKey: Hashable {
    let id: StatusCommand.ID
    let title: String
    let output: AIResultHandlingMode?

    init(_ command: StatusCommand) {
        id = command.id
        title = command.title
        output = command.outputMode
    }
}

private struct MenuExampleView: View {
    let catalog: StatusCommandCatalog
    let application: String
    let mode: String
    let simulate: (UUID) -> Void

    @AppStorage(PreferenceKeys.recordHistory) private var recording = false
    @ViewState private var highlighted = 2
    @ViewState private var showingFan = false
    @ViewState private var notice: String?

    var body: some View {
        GeometryReader { area in
            let size = showingFan ? StatusFanGeometry.size : StatusSearchView.size(for: catalog)
            let scale = max(0.1, min(1, (area.size.width - 24) / size.width, (area.size.height - 30) / size.height))
            VStack(spacing: 8) {
                Group {
                    if showingFan {
                        fan
                    } else {
                        MenuListExample(catalog: catalog, application: application, mode: mode, activate: select) {
                            notice = nil
                            highlighted = 2
                            showingFan = true
                        }
                        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                    }
                }
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale)
                .frame(width: size.width * scale, height: size.height * scale)
                Text(notice ?? hint)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 10)
                    .frame(height: 22)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.horizontal, 10)
            }
            .frame(width: area.size.width, height: area.size.height)
        }
    }

    private var fan: some View {
        StatusFanView(
            commands: catalog.fan, highlighted: highlighted, application: application,
            mode: catalog.fan[highlighted]?.outputTitle(default: mode) ?? mode,
            historyCount: 0, recording: recording, appIcon: NSApp.applicationIconImage,
            onHoverIndex: { highlighted = $0 ?? 2 },
            onActivate: { index in
                if let command = catalog.fan[index] { select(command.id) }
            },
            onSearch: { select(.more) },
            onHistory: { select(.history) },
            onSettings: { select(.settings) },
            onDetails: { select(.details) }
        )
    }

    private var hint: String {
        catalog.commands.contains(where: \.isAgent) ? tr("点选 Agent 试看示例结果") : tr("还没有可用的 Agent，可切换到结果窗口试用")
    }

    // Intentionally no connection to the actual launcher or its action handlers.
    private func select(_ id: StatusCommand.ID) {
        switch id {
        case .agent(let agent): simulate(agent)
        case .more:
            notice = nil
            showingFan = false
        default:
            let title = catalog.commands.first { $0.id == id }?.title ?? tr("菜单栏")
            notice = title + " · " + tr("预览中不会执行此操作")
        }
    }
}

private struct MenuListExample: View {
    @StateObject private var input: PreviewInput
    let application: String
    let mode: String
    let activate: (StatusCommand.ID) -> Void
    let back: () -> Void

    init(catalog: StatusCommandCatalog, application: String, mode: String,
         activate: @escaping (StatusCommand.ID) -> Void, back: @escaping () -> Void) {
        _input = StateObject(wrappedValue: PreviewInput(catalog: catalog, activate: activate))
        self.application = application
        self.mode = mode
        self.activate = activate
        self.back = back
    }

    var body: some View {
        StatusSearchView(state: input.search, application: application, mode: mode,
                         appIcon: NSApp.applicationIconImage, activate: activate, back: back)
    }

    /// The embedded example has no launcher window to dispatch navigation.
    /// Only its own field consumes keys, never the surrounding editor.
    @MainActor
    private final class PreviewInput: NSObject, ObservableObject, NSTextFieldDelegate {
        let search: StatusSearchState
        let activate: (StatusCommand.ID) -> Void

        init(catalog: StatusCommandCatalog, activate: @escaping (StatusCommand.ID) -> Void) {
            search = StatusSearchState(catalog: catalog)
            self.activate = activate
            super.init()
            search.field.delegate = self
        }

        func controlTextDidChange(_ notification: Notification) {
            search.controlTextDidChange(notification)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            switch selector {
            case #selector(NSResponder.moveUp(_:)): search.move(-1)
            case #selector(NSResponder.moveDown(_:)): search.move(1)
            case #selector(NSResponder.insertNewline(_:)):
                if let item = search.visibleCommand(at: search.selection) { activate(item.id) }
            case #selector(NSResponder.cancelOperation(_:)): search.clear()
            default: return false
            }
            return true
        }
    }
}

/// Values only. In particular, Copy never dispatches a real clipboard action.
struct SettingsPreviewExample {
    let input: String
    let output: String
    let mode: AIResultHandlingMode

    init(agentID: UUID?, mode: AIResultHandlingMode) {
        self.mode = mode
        switch agentID {
        case AIAgent.translateID:
            input = InterfaceLanguage.current == .english ? "本周五进行设计评审。" : "The design review is on Friday."
            output = tr("本周五进行设计评审。")
        case AIAgent.summaryID:
            input = tr("周四下班前发来新稿，周五下午开会评审。")
            output = tr("周四交稿，周五评审。")
        case AIAgent.codeExplainID:
            input = "items.prefix(3)"
            output = tr("取出列表中的前 3 个元素。")
        default:
            input = tr("请在会前把更新后的方案发给我，我会核对预算。")
            output = tr("会前请发我最新方案，预算我来核对。")
        }
    }

    var actions: [ResultDockAction] {
        mode.manualActions.primary == .replaceSelection ? [.copy, .append, .replace] : [.copy, .replace, .append]
    }

    func document(after action: ResultDockAction?) -> String {
        let effect: AIResultHandlingMode = switch action {
        case .append: .appendAfterSelection
        case .replace: .replaceSelection
        case .copy, nil: mode
        }
        return switch effect {
        case .showFloatingPanel, .copyResult: input
        case .replaceSelection: output
        case .appendAfterSelection: input + "\n" + output
        }
    }
}
