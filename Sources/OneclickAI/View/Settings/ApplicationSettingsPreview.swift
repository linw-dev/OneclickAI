import AppKit
import SwiftUI

/// The controls save normal preferences. Only the adjacent simulated desktop
/// uses fictitious input. Keep both visible even at the 870 pt window minimum.
struct ApplicationPreviewEditor: View {
    let application: KnownApplicationPreset
    let agents: [AIAgent]
    @Binding var preferred: UUID?
    @Binding var handling: AIResultHandlingAppOption
    @Binding var showingResult: Bool
    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var layout = ResultWindowActionLayout.followMouse.rawValue

    var body: some View {
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: 16) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(tr("应用专属设置")).font(.system(size: 14, weight: .semibold))
                        field(tr("首选 Agent"), symbol: "sparkles") {
                            Picker(tr("首选 Agent"), selection: $preferred) {
                                Text(tr("自动选择")).tag(nil as UUID?)
                                ForEach(agents) { agent in
                                    Text(agent.name.isEmpty ? tr("未命名 Agent") : agent.name).tag(Optional(agent.id))
                                }
                            }
                        }
                        field(tr("完成动作"), symbol: "arrow.turn.down.right") {
                            Picker(tr("完成动作"), selection: $handling) {
                                ForEach(AIResultHandlingAppOption.allCases) { option in
                                    Text(option.resolvedMode?.displayName ?? tr("跟随全局")).tag(option)
                                }
                            }
                        }
                        Divider()
                        Text(tr("所有应用")).font(.system(size: 14, weight: .semibold))
                        field(tr("操作按钮布局"), symbol: "rectangle.split.3x1") {
                            Picker(tr("操作按钮布局"), selection: $layout) {
                                ForEach(ResultWindowActionLayout.allCases) { option in
                                    Text(option.displayName).tag(option.rawValue)
                                }
                            }
                        }
                        Text(tr("左侧设置立即保存。右侧仅演示效果。"))
                            .font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 10)
                    .padding(.trailing, 4)
                }
                ApplicationSettingsPreview(application: application, showingResult: $showingResult)
                    .frame(width: min(max(438, geometry.size.width * 0.61), geometry.size.width - 198))
                    .frame(maxHeight: 560)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .onChange(of: preferred) { _ in showingResult = false }
        .onChange(of: handling) { _ in showingResult = true }
        .onChange(of: layout) { _ in showingResult = true }
    }

    private func field<Control: View>(_ label: String, symbol: String, @ViewBuilder content: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(label, systemImage: symbol).foregroundStyle(Color.settingsMuted)
            content().labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A rehearsal with no execution target. The fan receives local callbacks only,
/// and the result actions can only change the local example.
struct ApplicationSettingsPreview: View {
    let application: KnownApplicationPreset

    @EnvironmentObject private var agents: AIAgentManager
    @EnvironmentObject private var services: AIServiceRegistry
    @EnvironmentObject private var workflows: CustomWorkflowManager
    @EnvironmentObject private var hotkeys: HotkeyManager
    @EnvironmentObject private var results: ResultHandlingManager

    @Binding var showingResult: Bool
    @ViewState private var simulatedAgentID: UUID?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let target = application.routeTarget
        let mode = results.mode(for: target)
        let preferred = StatusCommandCatalog.menuAgent(for: target, agents: agents.agents, hotkeys: hotkeys)
        VStack(spacing: 12) {
            Picker(tr("本地预览"), selection: $showingResult) {
                Text(tr("菜单栏")).tag(false)
                Text(tr("结果窗口")).tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 242)

            Group {
                if showingResult {
                    let agent = agents.agents.first { $0.id == simulatedAgentID } ?? preferred
                    ResultExampleView(application: application.displayName, agent: agent, mode: mode)
                        .id(mode.rawValue)
                } else {
                    let catalog = StatusCommandCatalog(
                        agents: agents.agents, services: services.enabledServices, workflows: workflows.workflows,
                        selectedAgentID: preferred?.id, agentsDamaged: agents.isDamaged,
                        workflowsBlocked: workflows.blockingIssue != nil
                    )
                    MenuExampleView(catalog: catalog, application: application.displayName, mode: mode) { id in
                        simulatedAgentID = id
                        showingResult = true
                    }
                }
            }
            .frame(width: StatusFanGeometry.size.width, height: 300)
            Label(tr("本地示例，不读取选区、不发送请求"), systemImage: "lock")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(alignment: .bottom) {
            if !reduceTransparency { SettingsContours().frame(height: 125).opacity(0.32) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .settingsSurface()
        .onChange(of: showingResult) { visible in
            if !visible { simulatedAgentID = nil }
        }
    }
}

private struct MenuExampleView: View {
    let catalog: StatusCommandCatalog
    let application: String
    let mode: AIResultHandlingMode
    let simulate: (UUID) -> Void

    @AppStorage(PreferenceKeys.recordHistory) private var recording = false
    @ViewState private var highlighted: Int? = 2
    @ViewState private var searching = false
    @ViewState private var query = ""
    @ViewState private var notice: String?
    @FocusState private var focused: Bool

    var body: some View {
        if searching {
            search
        } else {
            VStack(spacing: 0) {
                StatusFanView(
                    commands: catalog.fan, highlighted: highlighted, application: application,
                    mode: mode == .showFloatingPanel ? tr("仅预览") : mode.displayName,
                    historyCount: 0, recording: recording, appIcon: NSApp.applicationIconImage,
                    onHoverIndex: { highlighted = $0 ?? 2 },
                    onActivate: { index in
                        if let command = catalog.fan[index] { select(command) }
                    },
                    onSearch: showSearch,
                    onHistory: { explain(tr("历史记录")) },
                    onSettings: { explain(tr("设置")) },
                    onDetails: { explain(tr("详情")) }
                )
                Text(notice ?? hint)
                    .font(.callout)
                    .lineLimit(1)
                    .frame(height: 20)
            }
        }
    }

    private var hint: String {
        catalog.commands.contains(where: \.isAgent) ? tr("点选 Agent 试看示例结果") : tr("还没有可用的 Agent，可切换到结果窗口试用")
    }

    private var search: some View {
        let matches = catalog.matching(query)
        return VStack(spacing: 10) {
            HStack {
                Button(action: { searching = false }) {
                    Label(tr("返回扇形菜单"), systemImage: "chevron.left")
                }
                .labelStyle(.iconOnly)
                TextField(tr("搜索 Agent 或工作流"), text: $query)
                    .focused($focused)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { if let first = matches.first { select(first) } }
            }
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(matches) { command in
                        Button { select(command) } label: {
                            Label(command.title, systemImage: command.symbol)
                                .lineLimit(1)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .overlay {
                if matches.isEmpty { Text(tr("没有匹配的操作")).foregroundStyle(.secondary) }
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .onAppear { focused = true }
        .onExitCommand { searching = false }
    }

    private func showSearch() {
        query = ""
        notice = nil
        searching = true
    }

    private func select(_ command: StatusCommand) {
        switch command.id {
        case .agent(let id): simulate(id)
        case .more: showSearch()
        default: explain(command.title)
        }
    }

    private func explain(_ name: String) {
        searching = false
        notice = name + " · " + tr("预览中不会执行此操作")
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
        case .showFloatingPanel: input
        case .replaceSelection: output
        case .appendAfterSelection: input + "\n" + output
        }
    }
}

private struct ResultExampleView: View {
    let application: String
    let agent: AIAgent?
    let mode: AIResultHandlingMode

    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var layoutValue = ResultWindowActionLayout.followMouse.rawValue
    @ViewState private var edit: ResultDockAction?
    @ViewState private var copied = false

    private var feedback: String? {
        if copied { return tr("仅模拟复制，剪贴板未变") }
        switch edit {
        case .replace: return tr("练习 · 已模拟替换，原文未变")
        case .append: return tr("练习 · 已模拟增添，原文未变")
        default: return nil
        }
    }

    var body: some View {
        let layout = ResultWindowActionLayout(rawValue: layoutValue) ?? .followMouse
        let example = SettingsPreviewExample(agentID: agent?.id, mode: mode)
        VStack(spacing: 12) {
            HStack {
                Label(application, systemImage: "doc.text")
                Spacer()
                Text(mode.displayName).foregroundStyle(.secondary)
                Button {
                    edit = nil
                    copied = false
                } label: {
                    Label(tr("重置示例"), systemImage: "arrow.counterclockwise")
                }
                .labelStyle(.iconOnly)
            }
            .lineLimit(1)
            Text(verbatim: example.document(after: edit))
                .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                .padding(.horizontal, 12)
                .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))

            // For smart docking the example assumes a pointer to the left.
            // Never track the user's pointer or present the real floating panel.
            let stack = layout.usesSideRail ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 8))
            stack {
                if layout.usesSideRail { buttons(example, layout: layout) }
                VStack(alignment: .leading, spacing: 10) {
                    Label(agent?.name ?? tr("结果"), systemImage: "sparkles")
                        .font(.headline)
                        .lineLimit(1)
                    Text(verbatim: example.output)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(10)
                        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                }
                if !layout.usesSideRail { buttons(example, layout: layout) }
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: ResultPanelState.outerPanelCornerRadius)
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
            }
            Text(feedback ?? layout.displayName)
                .font(.callout)
        }
    }

    private func buttons(_ example: SettingsPreviewExample, layout: ResultWindowActionLayout) -> some View {
        let prominent = layout == .followMouse ? (agent?.dockAction ?? .copy) : example.actions.last
        let stack = layout.usesSideRail
            ? AnyLayout(VStackLayout(spacing: ResultPanelState.actionRailButtonSpacing))
            : AnyLayout(HStackLayout(spacing: ResultPanelState.horizontalActionBarSpacing))
        return stack {
            ForEach(example.actions, id: \.self) { action in
                ResultActionButton(title: action.title, prominent: prominent == action, inColumn: layout.usesSideRail,
                                   enabled: true) {
                    copied = action == .copy
                    if !copied { edit = action }
                }
            }
        }
    }
}
