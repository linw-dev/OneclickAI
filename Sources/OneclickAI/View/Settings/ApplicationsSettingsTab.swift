import AppKit
import SwiftUI

struct ApplicationsSettingsTab: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var managedApplicationsStore: ManagedApplicationsStore

    @ViewState private var browsing = ApplicationRuleBrowsing()
    @ViewState private var addingApp = false
    @ViewState private var pendingRemoval: [KnownApplicationPreset]?
    @ViewState private var runNumber = 0
    @ViewState private var previewOpen = true
    @ViewState private var station = ApplicationRouteStation.provider
    @ViewState private var appIcon: NSImage?

    private var selectedApplication: KnownApplicationPreset? {
        managedApplicationsStore.application(bundleIdentifier: appState.selectedApplicationSettingsBundleIdentifier)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let application = selectedApplication {
                header(application)
                ApplicationConfigurationDetailView(
                    application: application, appIcon: appIcon, station: $station,
                    previewOpen: previewOpen, runNumber: runNumber,
                    add: { addingApp = true }, remove: { pendingRemoval = [application] }
                )
                .id(application.id)
            } else {
                ApplicationRulesOverview(
                    browsing: browsing,
                    add: { addingApp = true },
                    clear: { pendingRemoval = managedApplicationsStore.managedApplications },
                    open: open, remove: { pendingRemoval = [$0] }
                )
            }
        }
        .task(id: selectedApplication?.id) {
            runNumber = 0
            appIcon = selectedApplication.flatMap {
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleIdentifier)
            }.map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
        .onChange(of: appState.showingApplicationPreview) { active in
            if !active { runNumber = 0 }
        }
        .sheet(isPresented: $addingApp) {
            AddManagedApplicationSheet(isPresented: $addingApp) { application in
                managedApplicationsStore.add(application)
                browsing = ApplicationRuleBrowsing()
                open(application)
            }
            .environmentObject(managedApplicationsStore)
        }
        .modifier(ApplicationRuleRemovalConfirmation(pending: $pendingRemoval))
    }

    private func open(_ application: KnownApplicationPreset) {
        appState.selectedApplicationSettingsBundleIdentifier = application.id
        appState.showingApplicationPreview = true
        previewOpen = true
        station = .provider
    }

    private func header(_ application: KnownApplicationPreset) -> some View {
        HStack(spacing: 12) {
            Button { appState.selectedApplicationSettingsBundleIdentifier = nil } label: {
                Label(tr("应用"), systemImage: "chevron.left")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.settingsAccent)
            .keyboardShortcut("[", modifiers: .command)
            .help(tr("返回应用列表") + " (⌘[)")
            .fixedSize()
            if !appState.showingApplicationPreview {
                Color.settingsLine.frame(width: 1, height: 20)
                ApplicationSwitcher(application: application, appIcon: appIcon, large: false) { addingApp = true }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) { headerActions }
                .buttonStyle(SettingsActionStyle())
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 24)
        .frame(height: 64)
        .overlay(alignment: .bottom) { Color.settingsLine.frame(height: 1) }
    }

    @ViewBuilder private var headerActions: some View {
        Button {
            appState.showingApplicationPreview.toggle()
        } label: {
            Label(appState.showingApplicationPreview ? tr("调用路径") : tr("返回应用规则"),
                  systemImage: appState.showingApplicationPreview ? "point.3.connected.trianglepath.dotted" : "chevron.backward")
        }
        .keyboardShortcut("p", modifiers: [.command, .option])
        if appState.showingApplicationPreview {
            Button {
                runNumber = 0
                previewOpen.toggle()
            } label: {
                Image(systemName: "sidebar.right")
                    .foregroundStyle(previewOpen ? Color.settingsAccent : Color.secondary)
            }
            .help(previewOpen ? tr("收起预览") : tr("展开预览"))
            .accessibilityLabel(previewOpen ? tr("收起预览") : tr("展开预览"))
            Button {
                previewOpen = true
                runNumber += 1
            } label: {
                Label(tr("试运行"), systemImage: "play.fill")
            }
            .buttonStyle(SettingsActionStyle(prominent: true))
            .keyboardShortcut("r", modifiers: .command)
            .help(tr("仅使用内置例文试运行") + " (⌘R)")
        }
    }
}

/// Freeze the confirmation targets so a change of selection or a newly added
/// app can never broaden what the user agreed to remove.
struct ApplicationRuleRemovalConfirmation: ViewModifier {
    @Binding var pending: [KnownApplicationPreset]?
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var apps: ManagedApplicationsStore
    @EnvironmentObject private var hotkeys: HotkeyManager
    @EnvironmentObject private var selection: AutoSelectionManager
    @EnvironmentObject private var results: ResultHandlingManager

    func body(content: Content) -> some View {
        let many = (pending?.count ?? 0) > 1
        let presented = Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
        return content.alert(many ? tr("清空应用规则？") : tr("移除此应用的设置？"),
                             isPresented: presented, presenting: pending) { targets in
            Button(many ? tr("清空全部") : tr("删除"), role: .destructive) { remove(targets) }
            Button(tr("取消"), role: .cancel) {}
        } message: { targets in
            if targets.count == 1, let app = targets.first {
                Text(tr("将移除 \(app.displayName) 的专属规则和快捷键，不会卸载应用。"))
            } else {
                Text(tr("将移除 \(targets.count) 个应用的专属规则和快捷键。全局设置、Agent 和工作流都会保留，不会卸载应用。"))
            }
        }
    }

    private func remove(_ targets: [KnownApplicationPreset]) {
        apps.removeRules(ApplicationRuleScope(targets)) { scope in
            hotkeys.removeApplicationRules(scope)
            selection.assignments.removeAll { scope.includes($0.bundleIdentifier) }
            results.assignments.removeAll { scope.includes($0.bundleIdentifier) }
        }
        if apps.application(bundleIdentifier: appState.selectedApplicationSettingsBundleIdentifier) == nil {
            appState.selectedApplicationSettingsBundleIdentifier = nil
        }
        if apps.managedApplications.isEmpty { appState.showingApplicationPreview = true }
    }
}

struct ApplicationSwitcher: View {
    @EnvironmentObject private var appState: AppState
    let application: KnownApplicationPreset
    let appIcon: NSImage?
    let large: Bool
    let add: () -> Void
    @ViewState private var choosing = false

    var body: some View {
        Button { choosing.toggle() } label: {
            HStack(spacing: 8) {
                if !large, let appIcon {
                    Image(nsImage: appIcon).resizable().frame(width: 27, height: 27)
                }
                Text(application.displayName)
                    .font(.system(size: large ? 21 : 16, weight: .semibold))
                    .lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.down.circle.fill")
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: large ? 17 : 14)).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("f", modifiers: .command)
        .help(tr("切换或添加应用") + " (⌘F)")
        .popover(isPresented: $choosing, arrowEdge: .bottom) {
            ApplicationRoutePicker(selected: application.id, close: { choosing = false }) { id in
                choosing = false
                appState.selectedApplicationSettingsBundleIdentifier = id
            } add: {
                choosing = false
                add()
            }
        }
    }
}

private struct ApplicationRoutePicker: View {
    @EnvironmentObject private var store: ManagedApplicationsStore
    let selected: String
    let close: () -> Void
    let select: (String) -> Void
    let add: () -> Void

    private func matches(_ search: String) -> [KnownApplicationPreset] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return store.managedApplications }
        return store.managedApplications.filter { app in
            app.displayName.localizedCaseInsensitiveContains(query) ||
            app.bundleIdentifier.localizedCaseInsensitiveContains(query) ||
            (app.appPath ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsPickerList(placeholder: tr("搜索应用名称或 Bundle Identifier"), currentID: selected, matches: matches,
                               choose: { select($0.id) }, close: close) { app in
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.displayName)
                    Text(app.bundleIdentifier).font(.caption).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer()
                if selected == app.id { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
            Divider()
            HStack {
                Button(action: add) { Label(tr("添加应用"), systemImage: "plus") }
                Spacer()
                Button { Task { await store.reloadInstalledApplications() } } label: {
                    Label(tr("刷新"), systemImage: "arrow.clockwise")
                }
                .disabled(store.isLoadingInstalledApplications)
            }
            .padding(12)
        }
        .frame(width: 398)
    }
}

private struct ApplicationConfigurationDetailView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @EnvironmentObject private var autoSelectionManager: AutoSelectionManager
    @EnvironmentObject private var resultHandlingManager: ResultHandlingManager
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager
    @EnvironmentObject private var registry: AIServiceRegistry
    @AppStorage(PreferenceKeys.useParallelServiceRace) private var compare = false
    @AppStorage(PreferenceKeys.parallelServiceMaxConcurrency) private var concurrency = 2

    let application: KnownApplicationPreset
    let appIcon: NSImage?
    @Binding var station: ApplicationRouteStation
    let previewOpen: Bool
    let runNumber: Int
    let add: () -> Void
    let remove: () -> Void

    var body: some View {
        let agent = StatusCommandCatalog.menuAgent(
            for: application.routeTarget, agents: agentManager.agents, hotkeys: hotkeyManager
        )
        let mode = agent?.outputMode ?? resultHandlingManager.mode(for: application.routeTarget)
        if appState.showingApplicationPreview {
            ApplicationPreviewEditor(
                application: application, icon: appIcon, preferredAgent: agent,
                preferred: preferredAgentID, handling: resultHandlingBinding, selection: autoSelectionBinding,
                previewOpen: previewOpen, runNumber: runNumber,
                add: add, remove: remove, inspect: { destination in
                    station = destination
                    appState.showingApplicationPreview = false
                }
            )
        } else {
            path(agent: agent, mode: mode)
        }
    }

    private func path(agent: AIAgent?, mode: AIResultHandlingMode) -> some View {
        let route = ApplicationRoute(agent: agent, services: registry.enabledServices,
                                     mode: mode, compare: compare, maximumConcurrent: concurrency)
        return GeometryReader { proxy in
            pathContents(agent: agent, mode: mode, route: route, spacious: proxy.size.height >= 555)
        }
    }

    private func pathContents(agent: AIAgent?, mode: AIResultHandlingMode, route: ApplicationRoute, spacious: Bool) -> some View {
        VStack(spacing: 0) {
            ApplicationRoutePath(spacious: spacious, application: application, icon: appIcon, agent: agent,
                                 mode: mode, route: route, station: $station)
                .padding(.horizontal, 24)
                .padding(.top, 20)
            if station == .provider {
                ApplicationRouteProviders(agent: agent, route: route)
            } else {
                SettingsForm {
                    switch station {
                    case .application:
                        selectionRules
                        shortcuts
                        applicationDetails
                    case .agent:
                        preferredAgent(agent)
                        shortcuts
                    case .result:
                        resultRules
                    case .provider:
                        EmptyView()
                    }
                }
                .id(station)
            }
        }
    }

    private func preferredAgent(_ agent: AIAgent?) -> some View {
        SettingsGroup(tr("首选 Agent")) {
            SettingsPicker(tr("菜单栏默认操作"), selection: preferredAgentID) {
                Text(tr("自动选择")).tag(nil as UUID?)
                ForEach(agentManager.agents) { item in
                    Text(item.name.isEmpty ? tr("未命名 Agent") : item.name).lineLimit(1).tag(Optional(item.id))
                }
            }
            .disabled(agentManager.agents.isEmpty)
            if let agent {
                Button(tr("编辑 Agent")) { appState.showSettingsAgent(agent.id, section: .profile) }
            }
            Text(tr("自动选择会优先使用本应用的首条有效 Agent 规则，否则选用列表首项。各快捷键仍按自己的规则执行。"))
                .font(.system(size: 12))
                .foregroundStyle(Color.settingsMuted)
        }
    }

    private var preferredAgentID: Binding<UUID?> {
        Binding(
            get: { hotkeyManager.preferredAgentID(for: application) },
            set: { id in
                if let id { hotkeyManager.setPreferredAgent(id, for: application) }
                else { hotkeyManager.clearPreferredAgent(for: application) }
            }
        )
    }

    private var applicationDetails: some View {
        SettingsGroup(tr("应用信息")) {
            LabeledContent("Bundle Identifier") {
                Text(application.bundleIdentifier).textSelection(.enabled)
            }
            if let path = application.appPath, !path.isEmpty {
                LabeledContent(tr("路径")) {
                    Text(path).textSelection(.enabled).multilineTextAlignment(.trailing)
                }
            }
            Button(tr("移除应用设置"), role: .destructive, action: remove)
        }
    }

    private var shortcuts: some View {
        SettingsGroup {
            if addableLocalAgents.isEmpty && addableLocalWorkflows.isEmpty {
                Text(tr("当前应用里所有可新增的 Agent / 工作流都已配置完成。若要继续调整，可关闭某条全局规则，或修改现有应用专属规则。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
            }

            if effectiveApplicationShortcuts.isEmpty {
                Text(tr("当前应用暂无可用快捷键。可先去 Agent / 工作流页启用全局快捷键，或在这里新增应用专属规则。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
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
    }

    private var selectionRules: some View {
        SettingsGroup(tr("无选区自动选中")) {
            SettingsPicker(tr("自动选中行为"), selection: autoSelectionBinding) {
                ForEach(AutoSelectionAppOption.allCases) { option in
                    Text(option.title(globalMode: autoSelectionManager.defaultMode)).tag(option)
                }
            }
            Text(tr("当该应用内没有显式选区时，可先自动选中当前行或当前段落，再继续执行快捷键对应的 Agent / 工作流处理。"))
                .font(.system(size: 12))
                .foregroundStyle(Color.settingsMuted)
        }
    }

    private var resultRules: some View {
        SettingsGroup(tr("AI 完成后动作")) {
            SettingsPicker(tr("完成动作"), selection: resultHandlingBinding) {
                ForEach(AIResultHandlingAppOption.allCases) { option in
                    Text(option.title(globalMode: resultHandlingManager.defaultMode)).tag(option)
                }
            }
            Text(tr("可为当前应用单独指定处理完成后的默认动作：回填、增添，或仅显示结果浮窗。"))
                .font(.system(size: 12))
                .foregroundStyle(Color.settingsMuted)
        }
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
                .settingsInput()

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
