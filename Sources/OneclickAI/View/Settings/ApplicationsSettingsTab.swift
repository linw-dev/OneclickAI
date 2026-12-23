import SwiftUI

struct ApplicationsSettingsTab: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var managedApplicationsStore: ManagedApplicationsStore
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @EnvironmentObject private var autoSelectionManager: AutoSelectionManager
    @EnvironmentObject private var resultHandlingManager: ResultHandlingManager
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager

    @ViewState private var selectedBundleIdentifier: String?
    @ViewState private var isPresentingAddSheet = false
    @ViewState private var searchText = ""
    @ViewState private var hoveredBundleIdentifier: String?

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                HStack(spacing: SettingsSidebarMetrics.controlRowSpacing) {
                    Button {
                        isPresentingAddSheet = true
                    } label: {
                        Label(tr("添加应用"), systemImage: "plus")
                    }

                    Button {
                        Task {
                            await managedApplicationsStore.reloadInstalledApplications()
                        }
                    } label: {
                        Label(tr("刷新"), systemImage: "arrow.clockwise")
                    }
                    .labelStyle(.iconOnly)
                    .help(tr("刷新"))
                    .disabled(managedApplicationsStore.isLoadingInstalledApplications)

                    Spacer()

                    Button(role: .destructive) {
                        removeSelectedApplication()
                    } label: {
                        Label(tr("删除"), systemImage: "trash")
                    }
                    .disabled(selectedApplication == nil)
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                SettingsSidebarSearchField(
                    placeholder: tr("搜索应用名称或 Bundle Identifier"),
                    text: $searchText
                )

                List {
                    ForEach(filteredApplications) { application in
                        SettingsSidebarSelectableContainer(
                            isSelected: selectedBundleIdentifier == application.bundleIdentifier,
                            isHovered: hoveredBundleIdentifier == application.bundleIdentifier
                        ) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(application.displayName)
                                Text(application.bundleIdentifier)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedBundleIdentifier = application.bundleIdentifier
                        }
                        .onHover { hovering in
                            if hovering {
                                hoveredBundleIdentifier = application.bundleIdentifier
                            } else if hoveredBundleIdentifier == application.bundleIdentifier {
                                hoveredBundleIdentifier = nil
                            }
                        }
                    }
                }
                .overlay {
                    if filteredApplications.isEmpty {
                        SettingsEmptyStateView(
                            title: managedApplicationsStore.managedApplications.isEmpty ? tr("暂无应用配置") : tr("没有匹配的应用"),
                            systemImage: managedApplicationsStore.managedApplications.isEmpty ? "app.dashed" : "magnifyingglass",
                            message: managedApplicationsStore.managedApplications.isEmpty
                                ? tr("点击“添加应用”，从当前电脑已安装的应用中加入并配置独立规则。")
                                : tr("请尝试调整搜索关键词。")
                        )
                    }
                }
            }
            .frame(minWidth: 280, idealWidth: 300, maxWidth: 340)

            Group {
                if let selectedApplication {
                    ApplicationConfigurationDetailView(application: selectedApplication)
                } else {
                    SettingsEmptyStateView(
                        title: tr("请选择应用"),
                        systemImage: "sidebar.left",
                        message: tr("左侧选择一个应用后，可在右侧查看全局启用的 Agent / 工作流，并继续为当前应用新增专属快捷键规则、自动选中与完成动作。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            await managedApplicationsStore.refreshInstalledApplicationsIfNeeded()
            syncPreferredApplicationSelection()
        }
        .onChange(of: managedApplicationsStore.managedApplications) { applications in
            if applications.contains(where: { $0.bundleIdentifier == selectedBundleIdentifier }) {
                return
            }
            selectedBundleIdentifier = filteredApplications.first?.bundleIdentifier
        }
        .onChange(of: appState.selectedSettingsTab) { tab in
            guard tab == .applications else { return }
            syncPreferredApplicationSelection()
        }
        .onChange(of: appState.selectedApplicationSettingsBundleIdentifier) { _ in
            syncPreferredApplicationSelection()
        }
        .onChange(of: searchText) { _ in
            synchronizeSelectedApplication()
        }
        .sheet(isPresented: $isPresentingAddSheet) {
            AddManagedApplicationSheet(isPresented: $isPresentingAddSheet) { application in
                searchText = ""
                managedApplicationsStore.add(application)
                selectedBundleIdentifier = application.bundleIdentifier
            }
            .environmentObject(managedApplicationsStore)
        }
    }

    private var filteredApplications: [KnownApplicationPreset] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return managedApplicationsStore.managedApplications }
        return managedApplicationsStore.managedApplications.filter { application in
            application.displayName.localizedCaseInsensitiveContains(query) ||
            application.bundleIdentifier.localizedCaseInsensitiveContains(query) ||
            (application.appPath ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedApplication: KnownApplicationPreset? {
        managedApplicationsStore.application(bundleIdentifier: selectedBundleIdentifier)
    }

    private func removeSelectedApplication() {
        guard let selectedApplication else { return }
        hotkeyManager.removeAssignment(for: selectedApplication, clearShortcut: true)
        hotkeyManager.removeAgentShortcuts(for: selectedApplication, clearShortcut: true)
        hotkeyManager.removeWorkflowShortcuts(for: selectedApplication, clearShortcut: true)
        autoSelectionManager.removeAssignment(for: selectedApplication)
        resultHandlingManager.removeAssignment(for: selectedApplication)
        managedApplicationsStore.remove(selectedApplication)
        selectedBundleIdentifier = filteredApplications.first?.bundleIdentifier
    }

    private func synchronizeSelectedApplication() {
        guard filteredApplications.contains(where: { $0.bundleIdentifier == selectedBundleIdentifier }) else {
            selectedBundleIdentifier = filteredApplications.first?.bundleIdentifier
            return
        }
    }

    private func syncPreferredApplicationSelection() {
        if let preferredBundleIdentifier = appState.selectedApplicationSettingsBundleIdentifier,
           managedApplicationsStore.managedApplications.contains(where: { $0.bundleIdentifier == preferredBundleIdentifier }) {
            searchText = ""
            selectedBundleIdentifier = preferredBundleIdentifier
            return
        }

        if selectedBundleIdentifier == nil {
            selectedBundleIdentifier = managedApplicationsStore.managedApplications.first?.bundleIdentifier
        }
    }
}

private struct ApplicationConfigurationDetailView: View {
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @EnvironmentObject private var autoSelectionManager: AutoSelectionManager
    @EnvironmentObject private var resultHandlingManager: ResultHandlingManager
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager

    let application: KnownApplicationPreset

    var body: some View {
        Form {
            Section(tr("应用信息")) {
                LabeledContent(tr("名称")) {
                    Text(application.displayName)
                }
                LabeledContent("Bundle Identifier") {
                    Text(application.bundleIdentifier)
                        .textSelection(.enabled)
                        .multilineTextAlignment(.trailing)
                }
                if let appPath = application.appPath, !appPath.isEmpty {
                    LabeledContent(tr("路径")) {
                        Text(appPath)
                            .textSelection(.enabled)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }

            Section {
                if addableLocalAgents.isEmpty && addableLocalWorkflows.isEmpty {
                    Text(tr("当前应用里所有可新增的 Agent / 工作流都已配置完成。若要继续调整，可关闭某条全局规则，或修改现有应用专属规则。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if effectiveApplicationShortcuts.isEmpty {
                    Text(tr("当前应用暂无可用快捷键。可先去 Agent / 工作流页启用全局快捷键，或在这里新增应用专属规则。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(effectiveApplicationShortcuts) { item in
                            switch item {
                            case .globalAgent(let assignment):
                                ApplicationGlobalAgentShortcutRow(
                                    application: application,
                                    assignment: assignment
                                )
                            case .globalWorkflow(let assignment):
                                ApplicationGlobalWorkflowShortcutRow(
                                    application: application,
                                    assignment: assignment
                                )
                            case .scopedAgent(let assignment):
                                ApplicationAgentShortcutRuleRow(
                                    assignment: assignment,
                                    selectableAgents: selectableAgents(for: assignment)
                                ) {
                                    hotkeyManager.removeAgentShortcut(assignment.id)
                                }
                            case .scopedWorkflow(let assignment):
                                ApplicationWorkflowShortcutRuleRow(
                                    assignment: assignment,
                                    selectableWorkflows: selectableWorkflows(for: assignment)
                                ) {
                                    hotkeyManager.removeWorkflowShortcut(assignment.id)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .listRowSeparator(.hidden)
                }
            } header: {
                HStack(spacing: 8) {
                    Text(tr("当前应用快捷键"))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Menu {
                        if !addableLocalAgents.isEmpty {
                            Section("Agent") {
                                ForEach(addableLocalAgents) { agent in
                                    Button(agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("未命名 Agent") : agent.name) {
                                        _ = hotkeyManager.addAgentShortcut(for: application, agentID: agent.id)
                                    }
                                }
                            }
                        }
                        if !addableLocalWorkflows.isEmpty {
                            Section(tr("工作流")) {
                                ForEach(addableLocalWorkflows) { workflow in
                                    Button(workflow.resolvedName) {
                                        _ = hotkeyManager.addWorkflowShortcut(for: application, workflowID: workflow.id)
                                    }
                                }
                            }
                        }
                        if addableLocalAgents.isEmpty && addableLocalWorkflows.isEmpty {
                            Text(tr("没有可新增项"))
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .menuStyle(.borderlessButton)
                    .controlSize(.small)
                    .disabled(addableLocalAgents.isEmpty && addableLocalWorkflows.isEmpty)
                    .help(addableLocalAgents.isEmpty && addableLocalWorkflows.isEmpty ? tr("当前应用可新增的 Agent / 工作流已全部配置") : tr("新增应用专属快捷键"))
                }
                .textCase(nil)
            }

            Section(tr("无选区自动选中")) {
                Picker(tr("自动选中行为"), selection: autoSelectionBinding) {
                    ForEach(AutoSelectionAppOption.allCases) { option in
                        Text(option.title(globalMode: autoSelectionManager.defaultMode)).tag(option)
                    }
                }
                Text(tr("当该应用内没有显式选区时，可先自动选中当前行或当前段落，再继续执行快捷键对应的 Agent / 工作流处理。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(tr("AI 完成后动作")) {
                Picker(tr("完成动作"), selection: resultHandlingBinding) {
                    ForEach(AIResultHandlingAppOption.allCases) { option in
                        Text(option.title(globalMode: resultHandlingManager.defaultMode)).tag(option)
                    }
                }
                Text(tr("可为当前应用单独指定处理完成后的默认动作：回填、增添，或仅显示结果浮窗。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var autoSelectionBinding: Binding<AutoSelectionAppOption> {
        Binding(
            get: { autoSelectionManager.option(for: application) },
            set: { autoSelectionManager.setOption($0, for: application) }
        )
    }

    private var resultHandlingBinding: Binding<AIResultHandlingAppOption> {
        Binding(
            get: { resultHandlingManager.option(for: application) },
            set: { resultHandlingManager.setOption($0, for: application) }
        )
    }

    private var scopedAgentShortcuts: [AgentShortcutAssignment] {
        hotkeyManager.agentShortcuts(for: application)
    }

    private var scopedWorkflowShortcuts: [WorkflowShortcutAssignment] {
        hotkeyManager.workflowShortcuts(for: application)
    }

    private var globalAgentShortcutAssignments: [AgentShortcutAssignment] {
        agentManager.agents.compactMap { hotkeyManager.globalAgentShortcut(for: $0.id) }
    }

    private var globalWorkflowShortcutAssignments: [WorkflowShortcutAssignment] {
        customWorkflowManager.workflows.compactMap { hotkeyManager.globalWorkflowShortcut(for: $0.id) }
    }

    private var globallyConfiguredAgentIDs: Set<UUID> {
        Set(globalAgentShortcutAssignments.map(\.agentID))
    }

    private var globallyConfiguredWorkflowIDs: Set<UUID> {
        Set(globalWorkflowShortcutAssignments.map(\.workflowID))
    }

    private var scopedAgentIDs: Set<UUID> {
        Set(scopedAgentShortcuts.map(\.agentID))
    }

    private var scopedWorkflowIDs: Set<UUID> {
        Set(scopedWorkflowShortcuts.map(\.workflowID))
    }

    private var addableLocalAgents: [AIAgent] {
        agentManager.agents.filter { agent in
            !globallyConfiguredAgentIDs.contains(agent.id) &&
            !scopedAgentIDs.contains(agent.id)
        }
    }

    private var addableLocalWorkflows: [CustomWorkflow] {
        customWorkflowManager.workflows.filter { workflow in
            !globallyConfiguredWorkflowIDs.contains(workflow.id) &&
            !scopedWorkflowIDs.contains(workflow.id)
        }
    }

    private var effectiveApplicationShortcuts: [ApplicationEffectiveShortcutItem] {
        let globalAgentItems = globalAgentShortcutAssignments.map { ApplicationEffectiveShortcutItem.globalAgent($0) }
        let globalWorkflowItems = globalWorkflowShortcutAssignments.map { ApplicationEffectiveShortcutItem.globalWorkflow($0) }
        let scopedAgentItems = scopedAgentShortcuts.map { ApplicationEffectiveShortcutItem.scopedAgent($0) }
        let scopedWorkflowItems = scopedWorkflowShortcuts.map { ApplicationEffectiveShortcutItem.scopedWorkflow($0) }
        return globalAgentItems + globalWorkflowItems + scopedAgentItems + scopedWorkflowItems
    }

    private func selectableAgents(for assignment: AgentShortcutAssignment) -> [AIAgent] {
        let occupiedScopedAgentIDs = Set(
            scopedAgentShortcuts
                .filter { $0.id != assignment.id }
                .map(\.agentID)
        )

        return agentManager.agents.filter { agent in
            if agent.id == assignment.agentID {
                return true
            }

            return !globallyConfiguredAgentIDs.contains(agent.id) &&
                !occupiedScopedAgentIDs.contains(agent.id)
        }
    }

    private func selectableWorkflows(for assignment: WorkflowShortcutAssignment) -> [CustomWorkflow] {
        let occupiedScopedWorkflowIDs = Set(
            scopedWorkflowShortcuts
                .filter { $0.id != assignment.id }
                .map(\.workflowID)
        )

        return customWorkflowManager.workflows.filter { workflow in
            if workflow.id == assignment.workflowID {
                return true
            }

            return !globallyConfiguredWorkflowIDs.contains(workflow.id) &&
                !occupiedScopedWorkflowIDs.contains(workflow.id)
        }
    }
}

private enum ApplicationEffectiveShortcutItem: Identifiable {
    case globalAgent(AgentShortcutAssignment)
    case globalWorkflow(WorkflowShortcutAssignment)
    case scopedAgent(AgentShortcutAssignment)
    case scopedWorkflow(WorkflowShortcutAssignment)

    var id: String {
        switch self {
        case .globalAgent(let assignment):
            return "global-agent-\(assignment.id.uuidString)"
        case .globalWorkflow(let assignment):
            return "global-workflow-\(assignment.id.uuidString)"
        case .scopedAgent(let assignment):
            return "scoped-agent-\(assignment.id.uuidString)"
        case .scopedWorkflow(let assignment):
            return "scoped-workflow-\(assignment.id.uuidString)"
        }
    }
}

private struct AddManagedApplicationSheet: View {
    @EnvironmentObject private var managedApplicationsStore: ManagedApplicationsStore
    @Binding var isPresented: Bool

    let onAdd: (KnownApplicationPreset) -> Void

    @ViewState private var searchText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(tr("添加应用"))
                    .font(.title3.weight(.semibold))
                Spacer()
                if managedApplicationsStore.isLoadingInstalledApplications {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            TextField(tr("搜索应用名称或 Bundle Identifier"), text: $searchText)
                .textFieldStyle(.roundedBorder)

            let applications = managedApplicationsStore.availableApplications(searchText: searchText)
            List(applications) { application in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(application.displayName)
                        Text(application.bundleIdentifier)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let appPath = application.appPath, !appPath.isEmpty {
                            Text(appPath)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Button(tr("添加")) {
                        onAdd(application)
                        isPresented = false
                    }
                }
            }
            .overlay {
                if applications.isEmpty && !managedApplicationsStore.isLoadingInstalledApplications {
                    SettingsEmptyStateView(
                        title: tr("没有可添加的应用"),
                        systemImage: "magnifyingglass",
                        message: tr("请尝试刷新应用列表，或调整搜索关键词。")
                    )
                }
            }

            HStack {
                Spacer()
                Button(tr("关闭")) {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 720, height: 520)
        .task {
            await managedApplicationsStore.refreshInstalledApplicationsIfNeeded()
        }
    }
}
