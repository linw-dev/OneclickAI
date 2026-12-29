import SwiftUI

enum AgentSettingsSection: Hashable {
    case profile, bindings, shortcuts
}

struct AgentManagementTab: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @ViewState private var confirmDelete = false

    var body: some View {
        if agentManager.isDamaged {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.orange)
                Text(tr("无法读取 Agent 配置，已暂停调用。")).font(.headline)
                Text(tr("原数据仍在本机。请检查应用版本或恢复备份后重新载入。独立工作流仍可使用。"))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 440)
                Button(tr("重新载入")) { agentManager.retryLoading() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            editor
        }
    }

    private var selected: AIAgent? {
        agentManager.agents.first { $0.id == appState.selectedAgentSettingsID } ?? agentManager.agents.first
    }

    private func name(_ agent: AIAgent) -> String {
        agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("未命名 Agent") : agent.name
    }

    private var editor: some View {
        VStack(spacing: 0) {
            SettingsObjectHeader(title: selected.map(name) ?? "Agent", section: .agents, currentID: selected?.id,
                                 placeholder: tr("搜索 Agent 名称或 Prompt"), matches: filtered,
                                 choose: { appState.showSettingsAgent($0.id, section: appState.agentSettingsSection) }) {
                if let selected {
                    AgentIconBadgeView(imageData: selected.iconImagePNGData, text: selected.resolvedIconText, size: 34)
                } else { Image(systemName: "sparkles") }
            } row: { agent in
                AgentIconBadgeView(imageData: agent.iconImagePNGData, text: agent.resolvedIconText, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name(agent)).lineLimit(1)
                    Text(agent.serviceBindingSummary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if let shortcut = hotkeyManager.globalAgentShortcut(for: agent.id) {
                    Text(hotkeyManager.shortcutDescription(for: shortcut)).foregroundStyle(.secondary)
                }
                if selected?.id == agent.id { Image(systemName: "checkmark").accessibilityHidden(true) }
            } actions: {
                Button(action: create) { Label(tr("新增 Agent"), systemImage: "plus") }
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label(tr("删除"), systemImage: "trash").labelStyle(.iconOnly)
                }
                .help(tr("删除"))
                .disabled(selected == nil || agentManager.agents.count <= 1)
                .alert(tr("删除当前 Agent 和关联的快捷键？"), isPresented: $confirmDelete) {
                    Button(tr("删除"), role: .destructive) {
                        if let selected { agentManager.delete(selected) }
                        appState.selectedAgentSettingsID = agentManager.agents.first?.id
                        appState.selectedAgentProviderID = nil
                    }
                    Button(tr("取消"), role: .cancel) {}
                }
            }

            if let selected {
                Picker("Agent", selection: $appState.agentSettingsSection) {
                    Text(tr("基础信息")).tag(AgentSettingsSection.profile)
                    Text(tr("供应商与参数覆盖")).tag(AgentSettingsSection.bindings)
                    Text(tr("快捷键与结果")).tag(AgentSettingsSection.shortcuts)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

                AgentConfigurationDetailView(agent: Binding(
                    get: { agentManager.agents.first(where: { $0.id == selected.id }) ?? selected },
                    set: { agentManager.update($0) }
                ))
                .id(selected.id)
            } else {
                SettingsEmptyStateView(title: tr("暂无 Agent"), systemImage: "sparkles",
                                       message: tr("点击“新增 Agent”创建一个新的 AI Agent，并在右侧直接编辑。"))
            }
        }
    }

    private func filtered(_ text: String) -> [AIAgent] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return agentManager.agents.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) ||
                $0.systemPrompt.localizedCaseInsensitiveContains(query)
        }
    }

    private func create() {
        let agent = AIAgent(id: UUID(), name: tr("新 Agent"), systemPrompt: "", temperature: 0.2, maxTokens: 1024)
        agentManager.upsert(agent)
        appState.showSettingsAgent(agent.id, section: .profile)
    }
}

private struct AgentConfigurationDetailView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @Binding var agent: AIAgent

    var body: some View {
        switch appState.agentSettingsSection {
        case .profile:
            Form { AgentFormSections(draft: $agent, showsDefaultModelParameters: false) }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
        case .bindings:
            AgentServiceBindingsSplitView(agent: $agent, preferredServiceID: appState.selectedAgentProviderID)
                .padding(20)
        case .shortcuts:
            shortcuts
        }
    }

    private var shortcuts: some View {
        Form {
            Section {
                if let globalShortcutAssignment {
                    AgentGlobalShortcutRuleRow(
                        assignment: globalShortcutAssignment,
                    ) {
                        hotkeyManager.removeAgentShortcut(globalShortcutAssignment.id)
                    }
                } else {
                    Text(tr("当前 Agent 暂未配置全局快捷键。每个 Agent 仅支持一个全局快捷键；应用页仍可为同一应用配置多个 Agent 快捷键。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                SettingsSectionActionHeader(
                    title: tr("全局调用快捷键"),
                    buttonHelp: tr("新增全局快捷键"),
                    disabledButtonHelp: tr("该 Agent 已配置全局快捷键"),
                    isButtonEnabled: globalShortcutAssignment == nil
                ) {
                    _ = hotkeyManager.addGlobalAgentShortcut(agentID: agent.id)
                }
            }

            Section(tr("结果窗口")) {
                Picker(tr("智能停靠优先靠近"), selection: $agent.dockAction) {
                    ForEach(ResultDockAction.allCases, id: \.self) { action in
                        Text(action.title).tag(action)
                    }
                }
                Text(tr("仅影响按钮位置，不会自动写回。可在「通用 → 结果窗口」选择智能停靠。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var globalShortcutAssignment: AgentShortcutAssignment? {
        hotkeyManager.globalAgentShortcut(for: agent.id)
    }
}
