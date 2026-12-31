import Foundation

/// A menu snapshot contains only names, symbols and routing IDs. The app still
/// resolves the exact destination and validates it at execution time.
struct StatusCommand: Identifiable, Equatable, Sendable {
    enum ID: Hashable, Sendable {
        case agent(UUID), workflow(UUID)
        case setupAgents, setupServices, setupWorkflows, cancel, more
        case permissions, settings, history, details, quit, palette, manual
    }

    let id: ID
    let title: String
    let symbol: String
    let keywords: String
    var outputMode: AIResultHandlingMode?

    func outputTitle(default fallback: String) -> String {
        guard let outputMode else { return fallback }
        return outputMode == .showFloatingPanel ? tr("仅预览") : outputMode.displayName
    }

    fileprivate static let palette = Self(id: .palette, title: tr("动作面板"), symbol: "bolt.fill",
                                          keywords: "actions palette 输入 动作 快捷键")

    fileprivate static let manual = Self(id: .manual, title: tr("手动输入"), symbol: "text.cursor",
                                         keywords: "type paste input manual 输入 shuru")

    var isAgent: Bool {
        if case .agent = id { return true }
        return false
    }

    fileprivate static let setupAgents = Self(id: .setupAgents, title: tr("配置 Agent"), symbol: "person.crop.circle",
                                             keywords: "agent setup configure 配置 设置")
    fileprivate static let setupServices = Self(id: .setupServices, title: tr("配置服务"), symbol: "server.rack",
                                               keywords: "provider setup api 供应商 服务 配置 gongyingshang")
    fileprivate static let setupWorkflows = Self(id: .setupWorkflows, title: tr("配置工作流"), symbol: "square.stack.3d.up",
                                                keywords: "workflow setup 工作流 配置 gongzuoliu")
    fileprivate static let cancel = Self(id: .cancel, title: tr("停止"), symbol: "stop.circle",
                                        keywords: "cancel stop 取消 停止 tingzhi")
    fileprivate static let more = Self(id: .more, title: tr("更多"), symbol: "ellipsis", keywords: "")
    fileprivate static let permissions = Self(id: .permissions, title: tr("权限"), symbol: "lock.shield",
                                             keywords: "accessibility permission input monitoring 权限 辅助功能 输入监控 quanxian")
    fileprivate static let settings = Self(id: .settings, title: tr("设置"), symbol: "gearshape",
                                          keywords: "settings preferences 设置 shezhi")
    fileprivate static let history = Self(id: .history, title: tr("历史记录"), symbol: "clock.arrow.circlepath",
                                         keywords: "history 记录 历史 lishi")
    fileprivate static let details = Self(id: .details, title: tr("详情"), symbol: "slider.horizontal.3",
                                         keywords: "details menu shortcuts statistics 详情 菜单 快捷键 统计 xiangqing")
    fileprivate static let quit = Self(id: .quit, title: tr("退出应用"), symbol: "power", keywords: "quit exit 退出 tuichu")

    static func workflow(_ workflow: CustomWorkflow) -> Self {
        Self(id: .workflow(workflow.id), title: workflow.resolvedName,
             symbol: "arrow.triangle.branch", keywords: "workflow http 工作流 gongzuoliu",
             outputMode: workflow.outputMode)
    }

    static func agent(_ agent: AIAgent) -> Self {
        let title = agent.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let symbol: String
        let aliases: String
        switch title.lowercased() {
        case "翻译", "translate":
            (symbol, aliases) = ("character.bubble", "翻译 translate translation fanyi fy")
        case "润色", "polish":
            (symbol, aliases) = ("pencil", "润色 polish rewrite runse rs")
        case "总结", "summarize":
            (symbol, aliases) = ("text.alignleft", "总结 摘要 summarize summary zongjie zj")
        case "代码解释", "explain code":
            (symbol, aliases) = ("chevron.left.forwardslash.chevron.right", "代码解释 explain code daimajieshi dmjs")
        default:
            (symbol, aliases) = ("sparkles", "")
        }
        return Self(id: .agent(agent.id), title: title.isEmpty ? tr("未命名 Agent") : title,
                    symbol: symbol, keywords: "agent " + aliases, outputMode: agent.outputMode)
    }
}

struct StatusCommandCatalog: Sendable {
    let fan: [StatusCommand?]
    let commands: [StatusCommand]

    @MainActor
    static func menuAgent(
        for application: FrontmostApplicationInfo?, agents: [AIAgent], hotkeys: HotkeyManager
    ) -> AIAgent? {
        guard let bundle = application?.bundleIdentifier else { return agents.first }
        if let preferred = hotkeys.preferredAgentID(forBundleIdentifier: bundle),
           let agent = agents.first(where: { $0.id == preferred }) { return agent }
        // A one-off run must not move the next gesture to a different sector.
        let firstID = hotkeys.effectiveAgentShortcuts(forBundleIdentifier: bundle).first?.agentID
        return agents.first(where: { $0.id == firstID }) ?? agents.first
    }

    @MainActor
    static func current(for application: FrontmostApplicationInfo?) -> Self {
        let manager = AIAgentManager.shared
        let workflows = CustomWorkflowManager.shared
        let selected = menuAgent(for: application, agents: manager.agents, hotkeys: .shared)
        return Self(agents: manager.agents, services: AIServiceRegistry.shared.enabledServices,
                    workflows: workflows.workflows, selectedAgentID: selected?.id,
                    isProcessing: AppState.shared.isProcessing, agentsDamaged: manager.isDamaged,
                    workflowsBlocked: workflows.blockingIssue != nil)
    }

    init(
        agents: [AIAgent], services: [AIServiceConfig], workflows: [CustomWorkflow] = [],
        selectedAgentID: UUID? = nil, isProcessing: Bool = false,
        agentsDamaged: Bool = false, workflowsBlocked: Bool = false
    ) {
        if isProcessing {
            fan = [.details, .history, .cancel, .settings, .more]
            commands = [.cancel, .details, .history, .settings]
            return
        }

        // Same local checks as ProviderQuery.Configuration, validating shared
        // endpoint and header settings only once per provider across all Agents.
        let enabled = services.filter(\.isEnabled)
        let ready = enabled.filter { $0.setupIssue == nil }
        let available = agentsDamaged ? [] : agents.filter { agent in
            ready.contains { agent.isServiceIncluded($0.id) && $0.parameterIssue(for: agent) == nil }
        }.map(StatusCommand.agent)
        let runnableWorkflows = workflowsBlocked ? [] : workflows.filter { $0.selectionSetupIssue == nil }
        let selected = selectedAgentID ?? agents.first?.id
        let primary: StatusCommand
        if let selected, let resolved = available.first(where: { $0.id == .agent(selected) }) {
            primary = resolved
        } else if available.isEmpty, !runnableWorkflows.isEmpty {
            // An HTTP-only setup should open the same explicit picker. Never
            // dispatch a remote request from an implicit or fallback fan slot.
            primary = .palette
        } else if agentsDamaged || agents.isEmpty {
            primary = .setupAgents
        } else if enabled.isEmpty {
            primary = .setupServices
        } else {
            // Never silently substitute another Agent for an excluded one.
            let chosen = agents.first { $0.id == selected }
            primary = enabled.contains { chosen?.isServiceIncluded($0.id) == true } ? .setupServices : .setupAgents
        }

        let others = available.filter { $0.id != primary.id }
        fan = Self.slots(primary: primary, others: others)
        var list = [primary] + others
        for workflow in runnableWorkflows {
            list.append(.workflow(workflow))
        }
        let actions: [StatusCommand] = [.palette, .manual, .settings, .permissions, .history, .details, .setupAgents,
                                        .setupServices, .setupWorkflows, .quit]
        list.append(contentsOf: actions.filter { $0.id != primary.id })
        commands = list
    }

    private static func slots(primary: StatusCommand, others: [StatusCommand]) -> [StatusCommand?] {
        // Keep the familiar directions even if the user pins another Agent.
        // HTTP workflows require an intentional choice from the search list.
        var slots: [StatusCommand?] = [nil, nil, primary, nil, .more]
        let defaults = [(0, AIAgent.codeExplainID), (1, AIAgent.polishID), (3, AIAgent.summaryID)]
        for (index, id) in defaults {
            slots[index] = others.first { $0.id == .agent(id) }
        }
        let choices = others + [.permissions, .setupAgents, .setupWorkflows, .details]
        for index in [1, 3, 0] where slots[index] == nil {
            slots[index] = choices.first { !slots.contains($0) }
        }
        return slots
    }

    /// The resting list prioritizes text actions. Keep a missing preferred
    /// Agent's configuration at the top instead of silently retargeting Return.
    var visibleActions: [StatusCommand] {
        let actions = commands.filter {
            switch $0.id {
            case .agent, .workflow, .cancel: true
            default: false
            }
        }
        guard let primary = commands.first else { return actions }
        switch primary.id {
        case .setupAgents, .setupServices:
            return [primary] + (actions.isEmpty ? [.setupWorkflows] : actions)
        default:
            return actions
        }
    }

    /// Stable ordering within each rank keeps keyboard shortcuts predictable.
    /// Search never indexes prompts, templates, endpoints, credentials or history.
    func matching(_ query: String) -> [StatusCommand] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return commands }
        let terms = text.split(whereSeparator: \.isWhitespace)
        var groups = [[StatusCommand]](repeating: [], count: 4)
        for command in commands {
            let title = command.title.lowercased()
            if title == text {
                groups[0].append(command)
            } else if title.hasPrefix(text) {
                groups[1].append(command)
            } else if terms.allSatisfy({ title.contains($0) }) {
                groups[2].append(command)
            } else if terms.allSatisfy({ title.contains($0) || command.keywords.contains($0) }) {
                groups[3].append(command)
            }
        }
        return groups.flatMap { $0 }
    }
}
