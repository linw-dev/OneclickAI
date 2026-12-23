import SwiftUI

struct AgentManagementTab: View {
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @ViewState private var selectedAgentID: UUID?
    @ViewState private var searchText = ""
    @ViewState private var hoveredAgentID: UUID?
    @ViewState private var confirmDelete = false

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                HStack(spacing: SettingsSidebarMetrics.controlRowSpacing) {
                    Button {
                        searchText = ""
                        let newAgent = AIAgent(
                            id: UUID(),
                            name: tr("新 Agent"),
                            systemPrompt: "",
                            temperature: 0.2,
                            maxTokens: 1024
                        )
                        agentManager.upsert(newAgent)
                        selectedAgentID = newAgent.id
                    } label: {
                        Label(tr("新增 Agent"), systemImage: "plus")
                    }

                    Spacer()

                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label(tr("删除"), systemImage: "trash")
                    }
                    .disabled(selectedAgent == nil || agentManager.agents.count == 1)
                    .alert(tr("删除当前 Agent 和关联的快捷键？"), isPresented: $confirmDelete) {
                        Button(tr("删除"), role: .destructive, action: removeSelectedAgent)
                        Button(tr("取消"), role: .cancel) {}
                    }
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                SettingsSidebarSearchField(
                    placeholder: tr("搜索 Agent 名称或 Prompt"),
                    text: $searchText
                )

                List {
                    ForEach(filteredAgents) { agent in
                        SettingsSidebarSelectableContainer(
                            isSelected: selectedAgentID == agent.id,
                            isHovered: hoveredAgentID == agent.id
                        ) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    AgentIconBadgeView(imageData: agent.iconImagePNGData, text: agent.resolvedIconText, size: 30)
                                    Text(agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("未命名 Agent") : agent.name)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Spacer(minLength: 6)
                                    enabledBadge(for: agent)
                                }
                                Text(agent.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("尚未填写系统 Prompt") : agent.systemPrompt)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                Text(agent.serviceBindingSummary)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedAgentID = agent.id
                        }
                        .onHover { hovering in
                            if hovering {
                                hoveredAgentID = agent.id
                            } else if hoveredAgentID == agent.id {
                                hoveredAgentID = nil
                            }
                        }
                    }
                }
                .overlay {
                    if filteredAgents.isEmpty {
                        SettingsEmptyStateView(
                            title: agentManager.agents.isEmpty ? tr("暂无 Agent") : tr("没有匹配的 Agent"),
                            systemImage: agentManager.agents.isEmpty ? "brain" : "magnifyingglass",
                            message: agentManager.agents.isEmpty
                                ? tr("点击“新增 Agent”创建一个新的 AI Agent，并在右侧直接编辑。")
                                : tr("请尝试调整搜索关键词。")
                        )
                    }
                }
            }
            .frame(minWidth: 280, idealWidth: 300, maxWidth: 340)

            Group {
                if let selectedAgentBinding {
                    AgentConfigurationDetailView(agent: selectedAgentBinding)
                } else {
                    SettingsEmptyStateView(
                        title: tr("请选择 Agent"),
                        systemImage: "sidebar.left",
                        message: tr("左侧选择一个 Agent 后，可在右侧直接编辑名称、Prompt 与模型参数。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            if selectedAgentID == nil {
                selectedAgentID = agentManager.agents.first?.id
            }
        }
        .onChange(of: agentManager.agents) { agents in
            if agents.contains(where: { $0.id == selectedAgentID }) {
                return
            }
            selectedAgentID = filteredAgents.first?.id
        }
        .onChange(of: searchText) { _ in
            synchronizeSelectedAgent()
        }
    }

    private var filteredAgents: [AIAgent] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return agentManager.agents }
        return agentManager.agents.filter { agent in
            agent.name.localizedCaseInsensitiveContains(query) ||
            agent.systemPrompt.localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedAgent: AIAgent? {
        guard let selectedAgentID else { return nil }
        return agentManager.agents.first(where: { $0.id == selectedAgentID })
    }

    private var selectedAgentBinding: Binding<AIAgent>? {
        guard let selectedAgent else { return nil }
        return $agentManager.agents.element(selectedAgent)
    }

    private func removeSelectedAgent() {
        guard let selectedAgent else { return }
        agentManager.delete(selectedAgent)
        selectedAgentID = filteredAgents.first?.id
    }

    private func synchronizeSelectedAgent() {
        guard !filteredAgents.contains(where: { $0.id == selectedAgentID }) else { return }
        selectedAgentID = filteredAgents.first?.id
    }

    @ViewBuilder
    private func enabledBadge(for agent: AIAgent) -> some View {
        let isEnabled = hotkeyManager.globalAgentShortcut(for: agent.id) != nil
        Text(isEnabled ? tr("全局快捷键") : tr("菜单调用"))
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isEnabled ? Color.green.opacity(0.12) : Color.secondary.opacity(0.10))
            )
            .foregroundStyle(isEnabled ? Color.green : Color.secondary)
    }
}

private struct AgentConfigurationDetailView: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @Binding var agent: AIAgent

    var body: some View {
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

            AgentFormSections(draft: $agent, showsDefaultModelParameters: false)

            Section(tr("供应商与参数覆盖")) {
                AgentServiceBindingsSplitView(agent: $agent)
            }
        }
        .formStyle(.grouped)
    }

    private var globalShortcutAssignment: AgentShortcutAssignment? {
        hotkeyManager.globalAgentShortcut(for: agent.id)
    }
}
