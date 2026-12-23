import KeyboardShortcuts
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let workbench: WorkbenchModel
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var managedApplicationsStore: ManagedApplicationsStore
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @EnvironmentObject private var historyStore: HistoryStore
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @EnvironmentObject private var autoSelectionManager: AutoSelectionManager
    @EnvironmentObject private var resultHandlingManager: ResultHandlingManager
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager

    var body: some View {
        TabView(selection: $appState.selectedSettingsTab) {
            WorkbenchView(model: workbench)
                .tabItem { Label(tr("工作台"), systemImage: "rectangle.split.2x1") }
                .tag(SettingsTab.workbench)

            GeneralSettingsTab()
                .tabItem { Label(tr("通用"), systemImage: "gearshape") }
                .tag(SettingsTab.general)

            ServiceSettingsTab()
                .tabItem { Label(tr("供应商"), systemImage: "network") }
                .tag(SettingsTab.services)

            AgentManagementTab()
                .tabItem { Label("Agent", systemImage: "brain") }
                .tag(SettingsTab.agents)

            CustomWorkflowSettingsTab()
                .tabItem { Label(tr("工作流"), systemImage: "point.3.connected.trianglepath.dotted") }
                .tag(SettingsTab.workflows)

            ApplicationsSettingsTab()
                .tabItem { Label(tr("应用"), systemImage: "app.connected.to.app.below.fill") }
                .tag(SettingsTab.applications)

            HistorySettingsTab()
                .tabItem { Label(tr("历史记录"), systemImage: "clock.arrow.circlepath") }
                .tag(SettingsTab.history)
        }
        .padding(18)
    }
}

private enum GeneralSettingsSection: String, CaseIterable, Identifiable {
    case permissions
    case workflow
    case resultWindow
    case appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .permissions:
            return tr("权限与状态")
        case .workflow:
            return tr("工作流与处理")
        case .resultWindow:
            return tr("结果窗口")
        case .appearance:
            return tr("外观与菜单栏")
        }
    }

    var subtitle: String {
        switch self {
        case .permissions:
            return tr("辅助功能授权与快捷键运行状态")
        case .workflow:
            return tr("无选区自动选中、默认动作与服务策略")
        case .resultWindow:
            return tr("结果窗口位置、时长与置顶")
        case .appearance:
            return tr("深浅色外观、操作按钮与统计图表")
        }
    }

    var systemImage: String {
        switch self {
        case .permissions:
            return "checkmark.shield"
        case .workflow:
            return "point.3.connected.trianglepath.dotted"
        case .resultWindow:
            return "macwindow"
        case .appearance:
            return "paintbrush"
        }
    }
}

private struct SettingsSidebarNavigationRow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let isSelected: Bool
    let isHovered: Bool

    var body: some View {
        SettingsSidebarSelectableContainer(
            isSelected: isSelected,
            isHovered: isHovered
        ) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.accentColor.opacity(0.12))
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
    }
}

private enum SettingsSidebarMetrics {
    static let sectionSpacing: CGFloat = 12
    static let controlRowSpacing: CGFloat = 10
    static let outerHorizontalPadding: CGFloat = 10
    static let rowHorizontalPadding: CGFloat = 10
    static let rowVerticalPadding: CGFloat = 8
    static let rowCornerRadius: CGFloat = 12
    static let listRowHorizontalInset: CGFloat = 6
    static let listRowVerticalInset: CGFloat = 4
}

private struct SettingsSidebarSelectableContainer<Content: View>: View {
    let isSelected: Bool
    let isHovered: Bool
    var isDragging = false
    @ViewBuilder let content: () -> Content

    private var backgroundFill: Color {
        if isDragging {
            return Color.accentColor.opacity(0.22)
        }
        if isSelected {
            return Color.accentColor.opacity(0.16)
        }
        if isHovered {
            return Color.accentColor.opacity(0.09)
        }
        return Color.clear
    }

    private var strokeColor: Color {
        if isDragging {
            return Color.accentColor.opacity(0.92)
        }
        if isSelected {
            return Color.accentColor.opacity(0.50)
        }
        if isHovered {
            return Color.accentColor.opacity(0.28)
        }
        return Color.secondary.opacity(0.14)
    }

    private var strokeLineWidth: CGFloat {
        if isDragging {
            return 1.25
        }
        if isSelected {
            return 1.1
        }
        return 1
    }

    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SettingsSidebarMetrics.rowHorizontalPadding)
            .padding(.vertical, SettingsSidebarMetrics.rowVerticalPadding)
            .background(
                RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous)
                    .fill(backgroundFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous)
                    .stroke(
                        strokeColor,
                        style: StrokeStyle(lineWidth: strokeLineWidth, dash: isDragging ? [5, 4] : [])
                    )
            )
            .shadow(
                color: isDragging ? Color.accentColor.opacity(0.16) : .clear,
                radius: isDragging ? 8 : 0,
                y: isDragging ? 3 : 0
            )
            .scaleEffect(isDragging ? 0.985 : 1)
            .contentShape(RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous))
            .animation(.easeInOut(duration: 0.14), value: isHovered)
            .animation(.easeInOut(duration: 0.14), value: isSelected)
            .animation(.easeInOut(duration: 0.14), value: isDragging)
            .listRowInsets(
                EdgeInsets(
                    top: SettingsSidebarMetrics.listRowVerticalInset,
                    leading: SettingsSidebarMetrics.listRowHorizontalInset,
                    bottom: SettingsSidebarMetrics.listRowVerticalInset,
                    trailing: SettingsSidebarMetrics.listRowHorizontalInset
                )
            )
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

private struct SettingsSidebarSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, SettingsSidebarMetrics.rowHorizontalPadding)
        .padding(.vertical, SettingsSidebarMetrics.rowVerticalPadding)
        .background(
            RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)
    }
}

private struct GeneralSettingsTab: View {
    @ViewState private var selectedSection: GeneralSettingsSection? = .permissions
    @ViewState private var hoveredSection: GeneralSettingsSection?

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                List {
                    ForEach(GeneralSettingsSection.allCases) { section in
                        SettingsSidebarNavigationRow(
                            title: section.title,
                            subtitle: section.subtitle,
                            systemImage: section.systemImage,
                            isSelected: selectedSection == section,
                            isHovered: hoveredSection == section
                        )
                        .onTapGesture {
                            selectedSection = section
                        }
                        .onHover { hovering in
                            if hovering {
                                hoveredSection = section
                            } else if hoveredSection == section {
                                hoveredSection = nil
                            }
                        }
                    }
                }

                Text(tr("通用页集中管理权限、工作流、结果窗口与界面外观。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 280, idealWidth: 300, maxWidth: 340)

            Group {
                switch selectedSection ?? .permissions {
                case .permissions:
                    GeneralPermissionsDetailView()
                case .workflow:
                    GeneralWorkflowDetailView()
                case .resultWindow:
                    GeneralResultWindowDetailView()
                case .appearance:
                    GeneralAppearanceDetailView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct ServiceSettingsTab: View {
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @ViewState private var selectedServiceID: UUID?
    @ViewState private var searchText = ""
    @ViewState private var hoveredServiceID: UUID?
    @ViewState private var draggedServiceID: UUID?
    @ViewState private var currentDropTargetServiceID: UUID?
    @ViewState private var confirmReset = false
    @ViewState private var confirmDelete = false

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                HStack(spacing: SettingsSidebarMetrics.controlRowSpacing) {
                    Button {
                        searchText = ""
                        let newService = serviceRegistry.addCustomService()
                        selectedServiceID = newService.id
                    } label: {
                        Label(tr("新增供应商"), systemImage: "plus")
                    }

                    Spacer()

                    Button {
                        confirmReset = true
                    } label: {
                        Label(tr("恢复默认预置"), systemImage: "arrow.counterclockwise")
                    }
                    .labelStyle(.iconOnly)
                    .help(tr("恢复默认预置"))
                    .alert(tr("恢复供应商预置？"), isPresented: $confirmReset) {
                            Button(tr("恢复预置"), role: .destructive) {
                                searchText = ""
                                Task {
                                    if await serviceRegistry.resetToDefaults() {
                                        selectedServiceID = serviceRegistry.services.first?.id
                                    }
                                }
                            }
                            Button(tr("取消"), role: .cancel) {}
                        } message: {
                            Text(tr("将移除自定义供应商、连接参数和 API Key，并关闭全部供应商。"))
                        }

                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label(tr("删除"), systemImage: "trash")
                    }
                    .labelStyle(.iconOnly)
                    .help(tr("删除当前供应商"))
                    .disabled(selectedService == nil)
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                SettingsSidebarSearchField(
                    placeholder: tr("搜索供应商名称、类型或模型"),
                    text: $searchText
                )

                List {
                    ForEach(filteredServices) { service in
                        serviceRow(for: service)
                    }
                }
                .overlay {
                    if filteredServices.isEmpty {
                        SettingsEmptyStateView(
                            title: serviceRegistry.services.isEmpty ? tr("暂无供应商配置") : tr("没有匹配的供应商"),
                            systemImage: serviceRegistry.services.isEmpty ? "network" : "magnifyingglass",
                            message: serviceRegistry.services.isEmpty
                                ? tr("点击“新增供应商”创建一个 OpenAI 兼容供应商，并在右侧编辑详细参数。")
                                : tr("请尝试调整搜索关键词。")
                        )
                    }
                }

                Text(isFilteringServices
                     ? tr("搜索结果中暂不支持拖拽重排；清空搜索后，可直接拖拽左侧供应商列表调整优先级。")
                     : tr("支持 20+ OpenAI 兼容供应商，CLIProxyAPI 已优先预置。可直接拖拽左侧供应商列表调整优先级。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 280, idealWidth: 300, maxWidth: 340)

            Group {
                if let selectedServiceBinding {
                    ServiceConfigurationDetailView(
                        service: selectedServiceBinding,
                        onDelete: { confirmDelete = true }
                    )
                    .id(selectedServiceID)
                } else {
                    SettingsEmptyStateView(
                        title: tr("请选择供应商"),
                        systemImage: "sidebar.left",
                        message: tr("左侧选择一个供应商后，可在右侧编辑 API 地址、模型、Key、Header 与流式输出参数。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(CredentialStatus(store: serviceRegistry))
        .alert(tr("删除当前供应商？"), isPresented: $confirmDelete) {
            Button(tr("删除"), role: .destructive, action: removeSelectedService)
            Button(tr("取消"), role: .cancel) {}
        } message: {
            Text(tr("同时移除本机钥匙串中为该配置保存的 API Key。"))
        }
        .task {
            if selectedServiceID == nil {
                selectedServiceID = serviceRegistry.services.first?.id
            }
        }
        .onChange(of: serviceRegistry.services) { services in
            if services.contains(where: { $0.id == selectedServiceID }) {
                return
            }
            selectedServiceID = filteredServices.first?.id
        }
        .onChange(of: searchText) { _ in
            synchronizeSelectedService()
        }
    }

    private var filteredServices: [AIServiceConfig] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return serviceRegistry.services }
        return serviceRegistry.services.filter { service in
            service.displayName.localizedCaseInsensitiveContains(query) ||
            service.providerKind.rawValue.localizedCaseInsensitiveContains(query) ||
            service.model.localizedCaseInsensitiveContains(query) ||
            service.baseURL.localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedService: AIServiceConfig? {
        guard let selectedServiceID else { return nil }
        return serviceRegistry.services.first(where: { $0.id == selectedServiceID })
    }

    private var selectedServiceBinding: Binding<AIServiceConfig>? {
        guard let selectedService else { return nil }
        return Binding(
            get: { serviceRegistry.services.first { $0.id == selectedService.id } ?? selectedService },
            set: { serviceRegistry.update($0) }
        )
    }

    private func removeSelectedService() {
        guard let selectedService else { return }
        Task {
            if await serviceRegistry.delete(selectedService) { selectedServiceID = filteredServices.first?.id }
        }
    }

    private func synchronizeSelectedService() {
        guard !filteredServices.contains(where: { $0.id == selectedServiceID }) else { return }
        selectedServiceID = filteredServices.first?.id
    }

    private var isFilteringServices: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private func serviceRow(for service: AIServiceConfig) -> some View {
        let row = ServiceSidebarRow(
            service: service,
            isSelected: selectedServiceID == service.id,
            isHovered: hoveredServiceID == service.id,
            isDragging: draggedServiceID == service.id,
            showDragIndicator: !isFilteringServices
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedServiceID = service.id
        }
        .onHover { hovering in
            if hovering {
                hoveredServiceID = service.id
            } else if hoveredServiceID == service.id {
                hoveredServiceID = nil
            }
        }

        if isFilteringServices {
            row
        } else {
            row
                .onDrag {
                    draggedServiceID = service.id
                    currentDropTargetServiceID = nil
                    return NSItemProvider(object: service.id.uuidString as NSString)
                }
                .onDrop(
                    of: [UTType.text],
                    delegate: ServiceSidebarDropDelegate(
                        targetService: service,
                        draggedServiceID: $draggedServiceID,
                        currentDropTargetServiceID: $currentDropTargetServiceID,
                        moveService: { draggedID, targetID in
                            serviceRegistry.move(draggedServiceID: draggedID, to: targetID)
                        }
                    )
                )
        }
    }
}

private struct ServiceSidebarRow: View {
    let service: AIServiceConfig
    let isSelected: Bool
    let isHovered: Bool
    let isDragging: Bool
    let showDragIndicator: Bool

    private var displayName: String {
        let trimmed = service.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? service.providerKind.rawValue : trimmed
    }

    var body: some View {
        SettingsSidebarSelectableContainer(
            isSelected: isSelected,
            isHovered: isHovered,
            isDragging: isDragging
        ) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(service.isEnabled ? Color.green : Color.secondary.opacity(0.45))
                            .frame(width: 8, height: 8)
                        Text(displayName)
                            .font(.headline)
                            .lineLimit(1)
                    }

                    HStack(spacing: 8) {
                        Text(service.providerKind.rawValue)
                        Text("·")
                        Text(service.isEnabled ? tr("已启用") : tr("未启用"))
                        Text("·")
                        Text(tr("优先级 \(service.displayPriority)"))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Spacer(minLength: 8)

                if showDragIndicator {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(
                            isDragging
                                ? Color.accentColor
                                : (isHovered || isSelected ? Color.primary.opacity(0.88) : Color.secondary.opacity(0.55))
                        )
                        .padding(.trailing, 2)
                }
            }
        }
    }
}

private struct ServiceSidebarDropDelegate: DropDelegate {
    let targetService: AIServiceConfig
    @Binding var draggedServiceID: UUID?
    @Binding var currentDropTargetServiceID: UUID?
    let moveService: (UUID, UUID) -> Void

    func dropEntered(info: DropInfo) {
        guard let draggedServiceID,
              draggedServiceID != targetService.id,
              currentDropTargetServiceID != targetService.id
        else {
            return
        }

        currentDropTargetServiceID = targetService.id
        moveService(draggedServiceID, targetService.id)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        currentDropTargetServiceID = nil
        draggedServiceID = nil
        return true
    }

    func dropExited(info: DropInfo) {
        if currentDropTargetServiceID == targetService.id {
            currentDropTargetServiceID = nil
        }
    }
}

private struct AgentManagementTab: View {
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

private struct CustomWorkflowSettingsTab: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    @ViewState private var selectedWorkflowID: UUID?
    @ViewState private var searchText = ""
    @ViewState private var hoveredWorkflowID: UUID?
    @ViewState private var confirmDelete = false

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                HStack(spacing: SettingsSidebarMetrics.controlRowSpacing) {
                    Button {
                        searchText = ""
                        let newWorkflow = CustomWorkflow(
                            name: tr("新工作流 \(customWorkflowManager.workflows.count + 1)")
                        )
                        customWorkflowManager.upsert(newWorkflow)
                        selectedWorkflowID = newWorkflow.id
                        appState.selectedWorkflowSettingsID = newWorkflow.id
                    } label: {
                        Label(tr("新增工作流"), systemImage: "plus")
                    }

                    Spacer()

                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label(tr("删除"), systemImage: "trash")
                    }
                    .disabled(selectedWorkflow == nil)
                    .alert(tr("删除当前工作流？"), isPresented: $confirmDelete) {
                        Button(tr("删除"), role: .destructive, action: removeSelectedWorkflow)
                        Button(tr("取消"), role: .cancel) {}
                    } message: {
                        Text(tr("同时移除相关快捷键和钥匙串中保存的请求头。"))
                    }
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                SettingsSidebarSearchField(
                    placeholder: tr("搜索工作流名称、URL 或响应路径"),
                    text: $searchText
                )

                List {
                    ForEach(filteredWorkflows) { workflow in
                        SettingsSidebarSelectableContainer(
                            isSelected: selectedWorkflowID == workflow.id,
                            isHovered: hoveredWorkflowID == workflow.id
                        ) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(workflow.resolvedName)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Spacer(minLength: 6)
                                    Text(hotkeyManager.globalWorkflowShortcut(for: workflow.id) == nil ? tr("菜单调用") : tr("全局快捷键"))
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(hotkeyManager.globalWorkflowShortcut(for: workflow.id) == nil ? Color.secondary.opacity(0.10) : Color.green.opacity(0.12))
                                        )
                                        .foregroundStyle(hotkeyManager.globalWorkflowShortcut(for: workflow.id) == nil ? Color.secondary : Color.green)
                                }

                                Text(endpointSummary(for: workflow))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                Text(workflow.responseDisplayPath.isEmpty ? tr("显示字段：整包响应") : tr("显示字段：\(workflow.responseDisplayPath)"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedWorkflowID = workflow.id
                            appState.selectedWorkflowSettingsID = workflow.id
                        }
                        .onHover { hovering in
                            if hovering {
                                hoveredWorkflowID = workflow.id
                            } else if hoveredWorkflowID == workflow.id {
                                hoveredWorkflowID = nil
                            }
                        }
                    }
                }
                .overlay {
                    if filteredWorkflows.isEmpty {
                        SettingsEmptyStateView(
                            title: customWorkflowManager.workflows.isEmpty ? tr("暂无工作流") : tr("没有匹配的工作流"),
                            systemImage: customWorkflowManager.workflows.isEmpty ? "point.3.connected.trianglepath.dotted" : "magnifyingglass",
                            message: customWorkflowManager.workflows.isEmpty
                                ? tr("点击“新增工作流”，为当前选中文本配置自定义 URL、请求体模板与响应字段映射。")
                                : tr("请尝试调整搜索关键词。")
                        )
                    }
                }

                Text(tr("工作流会直接请求自定义 URL。可通过菜单栏调用，也可为它设置快捷键。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 280, idealWidth: 300, maxWidth: 340)

            Group {
                if let selectedWorkflowBinding {
                    CustomWorkflowConfigurationDetailView(workflow: selectedWorkflowBinding)
                        .id(selectedWorkflowID)
                } else {
                    SettingsEmptyStateView(
                        title: tr("请选择工作流"),
                        systemImage: "sidebar.left",
                        message: tr("左侧选择一个工作流后，可在右侧编辑 URL、请求体模板、全局快捷键和响应字段映射。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(CredentialStatus(store: customWorkflowManager))
        .task {
            syncPreferredWorkflowSelection()
        }
        .onChange(of: customWorkflowManager.workflows) { _ in
            if customWorkflowManager.workflows.contains(where: { $0.id == selectedWorkflowID }) {
                return
            }
            selectedWorkflowID = filteredWorkflows.first?.id
        }
        .onChange(of: appState.selectedSettingsTab) { tab in
            guard tab == .workflows else { return }
            syncPreferredWorkflowSelection()
        }
        .onChange(of: appState.selectedWorkflowSettingsID) { _ in
            guard appState.selectedSettingsTab == .workflows else { return }
            syncPreferredWorkflowSelection()
        }
        .onChange(of: searchText) { _ in
            synchronizeSelectedWorkflow()
        }
    }

    private var filteredWorkflows: [CustomWorkflow] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return customWorkflowManager.workflows }
        return customWorkflowManager.workflows.filter { workflow in
            workflow.resolvedName.localizedCaseInsensitiveContains(query) ||
            workflow.endpointURL.localizedCaseInsensitiveContains(query) ||
            workflow.httpMethod.displayName.localizedCaseInsensitiveContains(query) ||
            workflow.requestBodyMode.displayName.localizedCaseInsensitiveContains(query) ||
            workflow.responseBodyMode.displayName.localizedCaseInsensitiveContains(query) ||
            workflow.responseTextExtractionMode.displayName.localizedCaseInsensitiveContains(query) ||
            workflow.requestBodyTemplate.localizedCaseInsensitiveContains(query) ||
            workflow.responseDisplayPath.localizedCaseInsensitiveContains(query) ||
            workflow.responseApplyPath.localizedCaseInsensitiveContains(query) ||
            workflow.responseErrorPath.localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedWorkflow: CustomWorkflow? {
        guard let selectedWorkflowID else { return nil }
        return customWorkflowManager.workflows.first(where: { $0.id == selectedWorkflowID })
    }

    private var selectedWorkflowBinding: Binding<CustomWorkflow>? {
        guard let selectedWorkflow else { return nil }
        return Binding(
            get: { customWorkflowManager.workflows.first { $0.id == selectedWorkflow.id } ?? selectedWorkflow },
            set: { customWorkflowManager.update($0) }
        )
    }

    private func removeSelectedWorkflow() {
        guard let selectedWorkflow else { return }
        Task {
            guard await customWorkflowManager.delete(selectedWorkflow) else { return }
            hotkeyManager.removeWorkflowShortcuts(forWorkflowID: selectedWorkflow.id)
            selectedWorkflowID = filteredWorkflows.first?.id
            appState.selectedWorkflowSettingsID = selectedWorkflowID
        }
    }

    private func synchronizeSelectedWorkflow() {
        guard filteredWorkflows.contains(where: { $0.id == selectedWorkflowID }) else {
            selectedWorkflowID = filteredWorkflows.first?.id
            return
        }
    }

    private func syncPreferredWorkflowSelection() {
        if let preferredWorkflowID = appState.selectedWorkflowSettingsID,
           customWorkflowManager.workflows.contains(where: { $0.id == preferredWorkflowID }) {
            searchText = ""
            selectedWorkflowID = preferredWorkflowID
            return
        }

        if selectedWorkflowID == nil {
            selectedWorkflowID = customWorkflowManager.workflows.first?.id
        }
    }

    private func endpointSummary(for workflow: CustomWorkflow) -> String {
        let endpoint = workflow.trimmedEndpointURL
        if endpoint.isEmpty {
            return tr("\(workflow.httpMethod.displayName) · 未填写请求 URL")
        }
        return "\(workflow.httpMethod.displayName) · \(endpoint)"
    }
}

private struct CustomWorkflowConfigurationDetailView: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @Binding var workflow: CustomWorkflow

    @ViewState private var testInputText = ""
    @ViewState private var renderedRequestBodyText = ""
    @ViewState private var previewDisplayText = ""
    @ViewState private var previewApplyText = ""
    @ViewState private var previewErrorText = ""
    @ViewState private var previewRawResponseText = ""
    @ViewState private var previewStatusMessage: String?
    @ViewState private var isTestingRequest = false

    private let preprocessor = SelectionPreprocessor()

    var body: some View {
        Form {
            Section {
                if let globalShortcutAssignment {
                    WorkflowGlobalShortcutRuleRow(
                        assignment: globalShortcutAssignment,
                    ) {
                        hotkeyManager.removeWorkflowShortcut(globalShortcutAssignment.id)
                    }
                } else {
                    Text(tr("可直接从菜单栏使用此工作流。全局快捷键和针对某个应用的快捷键均为可选。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                SettingsSectionActionHeader(
                    title: tr("全局调用快捷键"),
                    buttonHelp: tr("新增全局快捷键"),
                    disabledButtonHelp: tr("该工作流已配置全局快捷键"),
                    isButtonEnabled: globalShortcutAssignment == nil
                ) {
                    _ = hotkeyManager.addGlobalWorkflowShortcut(workflowID: workflow.id)
                }
            }

            Section(tr("基础配置")) {
                TextField(tr("工作流名称"), text: $workflow.name)
                TextField(tr("请求 URL"), text: $workflow.endpointURL)
                Picker(tr("请求方法"), selection: $workflow.httpMethod) {
                    ForEach(CustomWorkflowHTTPMethod.allCases, id: \.self) { method in
                        Text(method.displayName).tag(method)
                    }
                }
                Picker(tr("请求体类型"), selection: $workflow.requestBodyMode) {
                    ForEach(CustomWorkflowRequestBodyMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Picker(tr("响应解析方式"), selection: $workflow.responseBodyMode) {
                    ForEach(CustomWorkflowResponseBodyMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Toggle(tr("允许不安全 TLS（跳过证书校验）"), isOn: $workflow.allowsInsecureTLS)
                EndpointNotice(address: workflow.trimmedEndpointURL)
                if workflow.requiresFullText {
                    Label(tr("模板引用了全文。调用时会尝试读取并发送当前输入框的全部内容或相应字段。"), systemImage: "doc.text.magnifyingglass")
                        .font(.caption).foregroundStyle(.orange)
                }
                if workflow.allowsInsecureTLS {
                    Label(tr("无法验证服务器身份。选区和凭据可能泄露，请仅在受信任的测试环境使用。"), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                }

                Text(tr("工作流不绑定供应商，会直接把请求发往上方 URL。若需要鉴权或其他请求头，请在下方自定义请求头中自行添加；完成动作遵循通用页 / 应用页中的规则。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(tr("这些配置项决定了工作流如何发请求、如何解释响应：可覆盖 GET / POST、JSON / 纯文本 / Form URL Encoded、纯文本提取方式，以及是否允许连接自签名证书接口。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if workflow.customHeaders.isEmpty {
                    Text(tr("当前未配置自定义请求头。若目标接口需要 Authorization、Cookie、Origin 或其他 Header，请在这里自行添加。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(workflow.customHeaders) { header in
                            WorkflowHeaderRow(header: $workflow.customHeaders.element(header),
                                              workflowID: workflow.id, endpoint: workflow.trimmedEndpointURL)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                SettingsSectionActionHeader(
                    title: tr("自定义请求头"),
                    buttonHelp: tr("新增请求头"),
                    disabledButtonHelp: tr("继续新增请求头"),
                    isButtonEnabled: true
                ) {
                    workflow.customHeaders.append(.init(name: workflow.customHeaders.isEmpty ? "Authorization" : ""))
                }
            }

            Section(tr("请求体模板")) {
                VStack(alignment: .leading, spacing: 8) {
                    TextEditor(text: $workflow.requestBodyTemplate)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 220)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                        )

                    Text(requestBodyTemplatePrimaryHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(requestBodyTemplateSecondaryHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section(tr("一键插入变量")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 8)], spacing: 8) {
                    ForEach(workflowVariableItems) { item in
                        Button {
                            insertWorkflowVariable(item.token)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.callout.weight(.medium))
                                Text(item.token)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text(tr("点击即可把变量插入到请求体模板末尾，方便快速组装请求内容。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(tr("响应映射")) {
                if workflow.responseBodyMode == .json {
                    TextField(tr("结果窗口显示字段路径（留空则显示整包 JSON）"), text: $workflow.responseDisplayPath)
                    TextField(tr("写回 / 增添字段路径（留空则沿用显示字段）"), text: $workflow.responseApplyPath)
                    TextField(tr("错误字段路径（可选）"), text: $workflow.responseErrorPath)

                    Text(tr("路径支持 `data.answer`、`result.output.text`、`choices[0].message.content` 这类点路径与数组下标写法。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Picker(tr("纯文本提取方式"), selection: $workflow.responseTextExtractionMode) {
                        ForEach(CustomWorkflowTextExtractionMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    if workflow.responseTextExtractionMode == .fullText {
                        Text(tr("当前会直接使用整段响应文本；结果窗口显示、写回和错误提示都不再配置单独表达式。"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        TextField(responseDisplayExpressionPlaceholder, text: $workflow.responseDisplayPath)
                        TextField(responseApplyExpressionPlaceholder, text: $workflow.responseApplyPath)
                        TextField(responseErrorExpressionPlaceholder, text: $workflow.responseErrorPath)
                    }

                    Text(responseTextExtractionHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section(tr("测试请求 / 预览响应字段映射")) {
                VStack(alignment: .leading, spacing: 8) {
                    TextEditor(text: $testInputText)
                        .frame(minHeight: 96)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                        )

                    HStack {
                        Button(isTestingRequest ? tr("测试中…") : tr("测试请求")) {
                            Task {
                                await runWorkflowPreview()
                            }
                        }
                        .disabled(isTestingRequest)

                        if let previewStatusMessage {
                            Text(previewStatusMessage)
                                .font(.caption)
                                .foregroundStyle(previewStatusMessage == tr("测试成功") ? Color.green : Color.secondary)
                        }
                    }

                    Text(previewHelpText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !renderedRequestBodyText.isEmpty {
                    WorkflowPreviewBlock(title: tr("渲染后的请求体"), text: renderedRequestBodyText)
                }

                if !previewRawResponseText.isEmpty {
                    WorkflowPreviewBlock(title: tr("原始响应"), text: previewRawResponseText)
                }

                if !previewDisplayText.isEmpty || !previewApplyText.isEmpty || !previewErrorText.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        WorkflowMappedValueRow(
                            title: tr("显示字段"),
                            path: workflow.responseDisplayPath,
                            value: previewDisplayText
                        )
                        WorkflowMappedValueRow(
                            title: tr("写回字段"),
                            path: workflow.responseApplyPath,
                            value: previewApplyText
                        )
                        WorkflowMappedValueRow(
                            title: tr("错误字段"),
                            path: workflow.responseErrorPath,
                            value: previewErrorText
                        )
                    }
                    .padding(.top, 2)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var globalShortcutAssignment: WorkflowShortcutAssignment? {
        hotkeyManager.globalWorkflowShortcut(for: workflow.id)
    }

    private var requestBodyTemplatePrimaryHint: String {
        switch workflow.requestBodyMode {
        case .json:
            return tr("模板必须是合法 JSON；占位符会按 JSON 片段直接替换，所以不要再手动给它加双引号。")
        case .rawText:
            return tr("模板会按纯文本原样发送，不再校验 JSON。适合直接把选中文本、脚本、SQL 或其他文本负载发给目标接口。")
        case .formURLEncoded:
            return tr("模板会按 application/x-www-form-urlencoded 发送，例如 `text={{selection.rawText}}&page=1`；占位符变量会自动做表单编码。")
        }
    }

    private var requestBodyTemplateSecondaryHint: String {
        switch workflow.requestBodyMode {
        case .json:
            return tr("如果你选中的内容本身就是网页请求负载 JSON，可直接使用 `{{selection.rawJSON}}` 作为整个请求体。")
        case .rawText:
            return tr("如果接口根本不需要请求体，可以直接留空；测试请求时也支持空输入。")
        case .formURLEncoded:
            return tr("如果你已经拿到完整表单串，可直接贴整段；若只想把当前选中文本作为某个字段，可把它插入到对应 key 的值位置。固定分隔符 `=` / `&` 请直接写在模板里。")
        }
    }

    private var previewHelpText: String {
        switch workflow.responseBodyMode {
        case .json:
            return tr("使用上方测试文本模拟“当前选中文本”，实际发起一次请求，并展示原始响应与 display / apply / error 字段映射结果。")
        case .plainText:
            return tr("使用上方测试文本模拟“当前选中文本”，实际发起一次请求，并按当前纯文本提取方式预览 display / apply / error 的结果。")
        }
    }

    private var responseDisplayExpressionPlaceholder: String {
        switch workflow.responseTextExtractionMode {
        case .fullText:
            return ""
        case .regex:
            return tr("结果窗口显示正则（命中后取第一个捕获组，否则取整段匹配）")
        case .cssSelector:
            return tr("结果窗口显示 CSS 选择器")
        case .xpath:
            return tr("结果窗口显示 XPath")
        }
    }

    private var responseApplyExpressionPlaceholder: String {
        switch workflow.responseTextExtractionMode {
        case .fullText:
            return ""
        case .regex:
            return tr("写回 / 增添正则（留空则沿用显示结果）")
        case .cssSelector:
            return tr("写回 / 增添 CSS 选择器（留空则沿用显示结果）")
        case .xpath:
            return tr("写回 / 增添 XPath（留空则沿用显示结果）")
        }
    }

    private var responseErrorExpressionPlaceholder: String {
        switch workflow.responseTextExtractionMode {
        case .fullText:
            return ""
        case .regex:
            return tr("错误提示正则（可选）")
        case .cssSelector:
            return tr("错误提示 CSS 选择器（可选）")
        case .xpath:
            return tr("错误提示 XPath（可选）")
        }
    }

    private var responseTextExtractionHint: String {
        switch workflow.responseTextExtractionMode {
        case .fullText:
            return tr("当前响应解析方式为“纯文本 / HTML”，会直接显示整个响应文本。")
        case .regex:
            return tr("正则模式支持 NSRegularExpression 语法；若表达式包含捕获组，则默认取第一个捕获组。")
        case .cssSelector:
            return tr("CSS 模式支持常见选择器：`tag`、`.class`、`#id`、`tag.class`、`父 子`、`父 > 子`、`[attr=value]`。提取结果默认取节点文本内容。")
        case .xpath:
            return tr("XPath 模式适合复杂 HTML 提取，例如 `//div[@class='answer']/text()`。提取结果默认按命中顺序换行拼接。")
        }
    }

    private func insertWorkflowVariable(_ token: String) {
        let trimmedTemplate = workflow.requestBodyTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTemplate.isEmpty {
            workflow.requestBodyTemplate = token
            return
        }

        workflow.requestBodyTemplate += workflow.requestBodyTemplate.hasSuffix("\n") ? token : "\n\(token)"
    }

    private func makePreviewSelection() -> SelectionSnapshot {
        let rawText = testInputText.trimmingCharacters(in: .whitespacesAndNewlines)
        // Testing a workflow must not disclose another app's identity.
        let application = FrontmostApplicationInfo(
            displayName: "Example Editor", bundleIdentifier: "test.example.editor", processIdentifier: 0
        )

        return .init(
            application: application,
            rawText: rawText,
            fullText: rawText,
            processed: preprocessor.prepare(rawText),
            focusedElement: nil,
            selectedRange: nil,
            selectionBounds: nil,
            insertionBounds: nil,
            capturedAt: Date(),
            autoSelectedMode: nil
        )
    }

    private func runWorkflowPreview() async {
        isTestingRequest = true
        defer { isTestingRequest = false }

        let service = CustomWorkflowService(workflow: workflow)
        let selection = makePreviewSelection()

        previewStatusMessage = nil
        previewDisplayText = ""
        previewApplyText = ""
        previewErrorText = ""
        previewRawResponseText = ""

        do {
            renderedRequestBodyText = try service.renderRequestBody(selection: selection)
            let preview = try await service.preview(selection: selection)
            renderedRequestBodyText = preview.requestBodyText
            previewDisplayText = preview.displayText
            previewApplyText = preview.applyText
            previewErrorText = preview.errorText ?? ""
            previewRawResponseText = preview.rawResponseText
            previewStatusMessage = tr("测试成功")
        } catch {
            if renderedRequestBodyText.isEmpty {
                renderedRequestBodyText = (try? service.renderRequestBody(selection: selection)) ?? ""
            }
            previewRawResponseText = error.localizedDescription
            previewStatusMessage = tr("测试失败：\(error.localizedDescription)")
        }
    }

    private var workflowVariableItems: [WorkflowVariableInsertItem] {
        [
            .init(title: tr("处理后文本"), token: "{{selection.processed.text}}"),
            .init(title: tr("原始文本"), token: "{{selection.rawText}}"),
            .init(title: tr("原始 JSON 负载"), token: "{{selection.rawJSON}}"),
            .init(title: tr("完整文本"), token: "{{selection.fullText}}"),
            .init(title: tr("完整 JSON 负载"), token: "{{selection.fullJSON}}"),
            .init(title: tr("检测语言"), token: "{{selection.processed.detectedLanguage}}"),
            .init(title: tr("文本分段"), token: "{{selection.processed.segments}}"),
            .init(title: tr("是否被归一化"), token: "{{selection.processed.wasNormalized}}"),
            .init(title: tr("应用名称"), token: "{{application.displayName}}"),
            .init(title: "Bundle Identifier", token: "{{application.bundleIdentifier}}"),
            .init(title: tr("工作流名称"), token: "{{workflow.name}}"),
            .init(title: tr("工作流 URL"), token: "{{workflow.url}}"),
        ]
    }
}

private struct WorkflowGlobalShortcutRuleRow: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: WorkflowShortcutAssignment
    let onDelete: () -> Void

    private enum Layout {
        static let modePickerWidth: CGFloat = 92
        static let shortcutControlWidth: CGFloat = 160
        static let shortcutControlHeight: CGFloat = 30
    }

    var body: some View {
        SettingsRuleCard(isError: hasRowIssue) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Text(tr("全局快捷键"))
                        .font(.headline)
                        .lineLimit(1)

                    if let rowIssueHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(hasShortcutConflict ? .red : .orange)
                            .help(rowIssueHint)
                    }
                }
                .frame(minWidth: 150, idealWidth: 190, maxWidth: .infinity, alignment: .leading)

                Picker(tr("触发键"), selection: modeBinding) {
                    Text("Fn").tag(ShortcutMode.fnKey)
                        .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                    Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: Layout.modePickerWidth)

                if assignment.mode == .keyboardShortcut {
                    shortcutRecorderSurface {
                        KeyboardShortcuts.Recorder(
                            for: hotkeyManager.keyboardShortcutName(for: assignment),
                            onChange: { shortcut in
                                hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                            }
                        )
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                } else {
                    shortcutRecorderSurface {
                        Text(tr("Fn 单键"))
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateWorkflowShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var shortcutConflictHint: String? {
        hotkeyManager.shortcutConflictHint(for: assignment)
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    private var rowIssueHint: String? {
        shortcutConflictHint ?? (assignment.mode == .fnKey ? hotkeyManager.fnUsageHint(for: assignment) : nil)
    }

    private var hasRowIssue: Bool {
        rowIssueHint != nil
    }

    @ViewBuilder
    private func shortcutRecorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 4)
            .frame(width: Layout.shortcutControlWidth, height: Layout.shortcutControlHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.46) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

private struct WorkflowPreviewBlock: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView {
                Text(text)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(minHeight: 80, maxHeight: 180)
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
            )
        }
    }
}

private struct WorkflowHeaderRow: View {
    @EnvironmentObject private var manager: CustomWorkflowManager
    @Binding var header: CustomWorkflowHeader
    let workflowID: UUID
    let endpoint: String
    @ViewState private var confirmDelete = false

    var body: some View {
        SettingsRuleCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField(tr("Header 名称"), text: $header.name)
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(tr("删除请求头"))
                    .alert(tr("删除请求头和已保存的值？"), isPresented: $confirmDelete) {
                        Button(tr("删除"), role: .destructive) {
                            Task { await manager.removeHeader(header.id, from: workflowID) }
                        }
                        Button(tr("取消"), role: .cancel) {}
                    }
                }
                CredentialEditor(title: tr("Header 值"), reference: header.credential, endpoint: endpoint) { value in
                    try await manager.setHeaderValue(value, headerID: header.id, workflowID: workflowID)
                }
                if header.trimmedName.lowercased() == "authorization" {
                    Text(tr("请输入完整值，含所需前缀，如 Bearer 和一个空格。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct WorkflowMappedValueRow: View {
    let title: String
    let path: String
    let value: String

    var body: some View {
        SettingsRuleCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.headline)
                    Text(path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("留空 = 默认") : path)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(value.isEmpty ? tr("未命中或未配置") : value)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(value.isEmpty ? .secondary : .primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct WorkflowVariableInsertItem: Identifiable {
    let id = UUID()
    let title: String
    let token: String
}

private struct GeneralPermissionsDetailView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    var body: some View {
        Form {
            Section(tr("辅助功能权限")) {
                LabeledContent(tr("当前状态")) {
                    Label(
                        appState.hasAccessibilityPermission ? tr("已授权") : tr("未授权"),
                        systemImage: appState.hasAccessibilityPermission ? "checkmark.shield.fill" : "exclamationmark.shield"
                    )
                    .foregroundStyle(appState.hasAccessibilityPermission ? .green : .orange)
                }

                HStack {
                    Button(tr("请求辅助功能权限")) {
                        appState.requestAccessibilityPermissionFromGuide()
                    }
                    Button(tr("打开系统辅助功能设置")) {
                        appState.openAccessibilitySettingsFromGuide()
                    }
                    Button(tr("刷新快捷键注册")) {
                        hotkeyManager.refreshRegistration()
                    }
                }
            }

            Section(tr("监控键盘输入")) {
                if hotkeyManager.requiresFnEventTap {
                    LabeledContent(tr("当前状态")) {
                        Label(
                            appState.inputMonitoringPermissionStatus.displayName,
                            systemImage: appState.inputMonitoringPermissionStatus.systemImage
                        )
                        .foregroundStyle(inputMonitoringTint)
                    }

                    Text(tr("当前至少有一条快捷键规则使用了 Fn 单键。部分设备 / 系统版本还需要“监控键盘输入”权限；若点击“请求输入监控权限”后系统未弹框，OneclickAI 会自动打开系统设置。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack {
                        Button(tr("请求输入监控权限")) {
                            appState.requestInputMonitoringPermissionFromGuide()
                        }

                        Button(tr("打开输入监控设置")) {
                            appState.openInputMonitoringSettingsFromGuide()
                        }

                        Button(tr("重新检查权限状态")) {
                            appState.recheckPermissionsFromGuide()
                        }
                    }
                } else {
                    Text(tr("当前没有任何快捷键规则使用 Fn 单键，因此通常不需要输入监控权限。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

        }
        .formStyle(.grouped)
    }

    private var inputMonitoringTint: Color {
        switch appState.inputMonitoringPermissionStatus {
        case .granted:
            return .green
        case .denied:
            return .orange
        case .unknown:
            return hotkeyManager.requiresFnEventTap ? .yellow : .secondary
        }
    }
}

private struct GeneralWorkflowDetailView: View {
    @EnvironmentObject private var autoSelectionManager: AutoSelectionManager
    @EnvironmentObject private var resultHandlingManager: ResultHandlingManager
    @AppStorage(PreferenceKeys.useParallelServiceRace) private var useParallelServiceRace = false
    @AppStorage(PreferenceKeys.parallelServiceMaxConcurrency) private var parallelServiceMaxConcurrency = 2

    var body: some View {
        Form {
            Section(tr("无选区时自动选中")) {
                Picker(tr("默认行为"), selection: $autoSelectionManager.defaultMode) {
                    ForEach(AutoSelectionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Text(tr("当当前应用中没有显式选区时，可先自动选中当前行或当前段落，再继续执行快捷键对应的 Agent / 工作流处理；应用页可继续覆盖该默认值。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(tr("默认动作")) {
                Picker(tr("AI 完成后默认动作"), selection: $resultHandlingManager.defaultMode) {
                    ForEach(AIResultHandlingMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            }

            Section(tr("服务策略")) {
                Toggle(tr("并发查询多个服务（关闭后优先走流式单服务回退）"), isOn: $useParallelServiceRace)
                Picker(tr("最大并发数"), selection: $parallelServiceMaxConcurrency) {
                    Text("2").tag(2)
                    Text("3").tag(3)
                    Text("4").tag(4)
                }
                .disabled(!useParallelServiceRace)
                Text(tr("开启后会并发查询多个已启用服务，并以最先成功结果作为主结果；结果窗口会按服务分组展示各返回内容。关闭后会优先使用单服务流式处理并在失败时自动回退。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(tr("最大并发数会限制同一时间同时发出的请求数量，其余供应商会排队补位。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct GeneralResultWindowDetailView: View {
    @AppStorage(PreferenceKeys.resultFloatingDisplayDuration) private var resultFloatingDisplayDuration = 6.0
    @AppStorage(PreferenceKeys.resultWindowPositionMode) private var resultWindowPositionMode = ResultWindowPositionMode.mouseRight.rawValue
    @AppStorage(PreferenceKeys.pinResultWindowWhenDisplayed) private var pinResultWindowWhenDisplayed = false
    @AppStorage(PreferenceKeys.resultWindowMaxHeightPercentage) private var resultWindowMaxHeightPercentage = ResultWindowMaxHeightOption.percent60.rawValue
    @AppStorage(PreferenceKeys.resultWindowExpandGroupsByDefault) private var resultWindowExpandGroupsByDefault = true

    var body: some View {
        Form {
            Section(tr("窗口布局")) {
                Picker(tr("窗口位置"), selection: $resultWindowPositionMode) {
                    ForEach(ResultWindowPositionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode.rawValue)
                    }
                }
                Toggle(tr("显示时自动置顶"), isOn: $pinResultWindowWhenDisplayed)
                Picker(tr("最大高度"), selection: $resultWindowMaxHeightPercentage) {
                    ForEach(ResultWindowMaxHeightOption.allCases) { option in
                        Text(option.displayName).tag(option.rawValue)
                    }
                }
            }

            Section(tr("服务分组")) {
                Toggle(tr("默认展开服务分组"), isOn: $resultWindowExpandGroupsByDefault)
                Text(resultWindowExpandGroupsByDefault
                     ? tr("结果页默认展开各服务正文，主结果会固定置顶。")
                     : tr("结果页默认仅展示各服务标题行，点击后再展开正文，主结果仍固定置顶。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(tr("自动关闭")) {
                HStack {
                    Stepper(value: $resultFloatingDisplayDuration, in: 0 ... 30, step: 1) {
                        Text(tr("结果浮窗显示时长"))
                    }
                    Spacer()
                    Text(resultFloatingDisplayDuration <= 0 ? tr("手动关闭") : tr("\(Int(resultFloatingDisplayDuration)) 秒"))
                        .foregroundStyle(.secondary)
                }
                Button(tr("重置窗口位置与大小")) {
                    FloatingPanel.shared.resetResultWindowFrame()
                }
            }

            Section(tr("说明")) {
                Text(tr("结果窗口支持显示在鼠标右侧、鼠标附近、屏幕右侧、屏幕中央或记住上次位置。0 秒表示不自动消失；若窗口已置顶则不会自动关闭。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct GeneralAppearanceDetailView: View {
    @EnvironmentObject private var appState: AppState
    @AppStorage(InterfaceLanguage.preferenceKey) private var language = InterfaceLanguage.system.rawValue
    @AppStorage(PreferenceKeys.appearancePreference) private var appearancePreference = AppearancePreference.system.rawValue
    @AppStorage(PreferenceKeys.showAgentIcons) private var showAgentIcons = true
    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var resultWindowActionLayout = ResultWindowActionLayout.bottomBar.rawValue
    @AppStorage(PreferenceKeys.statusMenuTrendRange) private var statusMenuTrendRange = StatusMenuTrendRange.days7.rawValue
    @AppStorage(PreferenceKeys.statusMenuTrendMetric) private var statusMenuTrendMetric = StatusMenuTrendMetric.invocations.rawValue
    @AppStorage(PreferenceKeys.statusMenuChartStyle) private var statusMenuChartStyle = StatusMenuChartStyle.line.rawValue

    var body: some View {
        Form {
            Section(tr("外观")) {
                Picker(tr("界面语言"), selection: $language) {
                    Text(tr("跟随系统")).tag(InterfaceLanguage.system.rawValue)
                    Text(verbatim: "English").tag(InterfaceLanguage.english.rawValue)
                    Text(verbatim: "简体中文").tag(InterfaceLanguage.simplifiedChinese.rawValue)
                }
                if language != InterfaceLanguage.selection.rawValue {
                    Text(tr("下次启动时生效。已保存的 Agent 名称、提示词和历史不会改变。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Picker(tr("界面外观"), selection: $appearancePreference) {
                    Text(tr("跟随系统")).tag(AppearancePreference.system.rawValue)
                    Text(tr("浅色")).tag(AppearancePreference.light.rawValue)
                    Text(tr("深色")).tag(AppearancePreference.dark.rawValue)
                }
                .onChange(of: appearancePreference) { _ in
                    appState.applyAppearancePreference()
                }
            }

            Section(tr("结果窗口")) {
                Picker(tr("操作按钮布局"), selection: $resultWindowActionLayout) {
                    ForEach(ResultWindowActionLayout.allCases) { layout in
                        Text(layout.displayName).tag(layout.rawValue)
                    }
                }

                Text((ResultWindowActionLayout(rawValue: resultWindowActionLayout) ?? .bottomBar).descriptionText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(tr("菜单栏")) {
                Toggle(tr("显示 Agent 图标"), isOn: $showAgentIcons)
                Text(tr("关闭后，BarMenu 中的 Agent 图标将隐藏，仅保留文字。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker(tr("默认时间范围"), selection: $statusMenuTrendRange) {
                    ForEach(StatusMenuTrendRange.allCases) { range in
                        Text(range.title).tag(range.rawValue)
                    }
                }

                Picker(tr("默认趋势指标"), selection: $statusMenuTrendMetric) {
                    ForEach(StatusMenuTrendMetric.allCases) { metric in
                        Text(metric.title).tag(metric.rawValue)
                    }
                }

                Picker(tr("默认图表样式"), selection: $statusMenuChartStyle) {
                    ForEach(StatusMenuChartStyle.allCases) { style in
                        Text(style.title).tag(style.rawValue)
                    }
                }

                Text(tr("这些设置会直接影响菜单栏面板中的 Agent 显示方式与历史趋势默认展示。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AgentShortcutAssignmentEditorView: View {
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: AgentShortcutAssignment
    let title: String
    let description: String
    var showsAgentPicker = true
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.headline)
                Spacer()
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }

            if showsAgentPicker {
                Picker(tr("调用 Agent"), selection: selectedAgentBinding) {
                    ForEach(agentManager.agents) { agent in
                        Text(agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("未命名 Agent") : agent.name)
                            .tag(agent.id)
                    }
                }
            }

            Picker(tr("触发键"), selection: modeBinding) {
                Text("Fn").tag(ShortcutMode.fnKey)
                    .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
            }
            .pickerStyle(.segmented)

            if assignment.mode == .keyboardShortcut {
                recorderSurface {
                    KeyboardShortcuts.Recorder(
                        tr("录制快捷键"),
                        name: hotkeyManager.keyboardShortcutName(for: assignment),
                        onChange: { shortcut in
                            hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                        }
                    )
                }
            } else {
                shortcutToken(title: tr("Fn 单键"))
            }

            LabeledContent(tr("当前组合键")) {
                Text(hotkeyManager.shortcutDescription(for: assignment))
                    .foregroundStyle(hasShortcutConflict ? .red : .secondary)
            }

            if let fnUsageHint = hotkeyManager.fnUsageHint(for: assignment) {
                Text(fnUsageHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let shortcutConflictHint = hotkeyManager.shortcutConflictHint(for: assignment) {
                Text(shortcutConflictHint)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var selectedAgentBinding: Binding<UUID> {
        Binding(
            get: { assignment.agentID },
            set: { hotkeyManager.updateAgentShortcut(assignment.id, agentID: $0) }
        )
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateAgentShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    @ViewBuilder
    private func shortcutToken(title: String) -> some View {
        HStack {
            Spacer(minLength: 0)
            Text(title)
                .font(.system(.body, design: .rounded).weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                )
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func recorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(hasShortcutConflict ? Color.red.opacity(0.045) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.42) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

private struct ApplicationsSettingsTab: View {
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

private struct SettingsRuleCard<Content: View>: View {
    var isError = false
    @ViewBuilder let content: () -> Content

    private var strokeColor: Color {
        isError ? Color.red.opacity(0.42) : Color.secondary.opacity(0.12)
    }

    private var fillColor: Color {
        isError ? Color.red.opacity(0.045) : Color(nsColor: .controlBackgroundColor)
    }

    var body: some View {
        content()
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(strokeColor, lineWidth: isError ? 1.1 : 1)
            )
    }
}

private struct SettingsSectionActionHeader: View {
    let title: String
    var buttonSystemImage = "plus"
    var buttonHelp: String
    var disabledButtonHelp: String? = nil
    var isButtonEnabled = true
    let action: () -> Void

    private enum Layout {
        static let rowHeight: CGFloat = 22
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .lineLimit(1)

            Spacer(minLength: 8)

            SettingsSectionActionButton(
                systemImage: buttonSystemImage,
                helpText: resolvedButtonHelp,
                isEnabled: isButtonEnabled,
                action: action
            )
        }
        .frame(minHeight: Layout.rowHeight, alignment: .center)
        .textCase(nil)
    }

    private var resolvedButtonHelp: String {
        if isButtonEnabled {
            return buttonHelp
        }
        return disabledButtonHelp ?? buttonHelp
    }
}

private struct SettingsSectionActionButton: View {
    let systemImage: String
    let helpText: String
    let isEnabled: Bool
    let action: () -> Void

    @ViewState private var isHovered = false

    private enum Layout {
        static let size: CGFloat = 20
        static let cornerRadius: CGFloat = 6.5
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: Layout.size, height: Layout.size)
                .contentShape(RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous))
        }
        .buttonStyle(SettingsSectionActionButtonStyle(isHovered: isHovered))
        .disabled(!isEnabled)
        .help(helpText)
        .onHover { hovering in
            guard isEnabled else {
                isHovered = false
                return
            }
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}

private struct SettingsSectionActionButtonStyle: ButtonStyle {
    let isHovered: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(foregroundColor(isPressed: configuration.isPressed))
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(backgroundColor(isPressed: configuration.isPressed))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(borderColor(isPressed: configuration.isPressed), lineWidth: borderWidth)
            )
            .scaleEffect(configuration.isPressed && isEnabled ? 0.96 : 1)
            .opacity(isEnabled ? 1 : 0.55)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }

    private var borderWidth: CGFloat {
        isEnabled && isHovered ? 0.9 : 0.7
    }

    private func foregroundColor(isPressed: Bool) -> Color {
        guard isEnabled else { return .secondary.opacity(0.75) }
        if isPressed {
            return Color(nsColor: .controlAccentColor).opacity(0.92)
        }
        if isHovered {
            return Color(nsColor: .controlAccentColor).opacity(0.84)
        }
        return .secondary
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        guard isEnabled else { return Color.secondary.opacity(0.035) }
        if isPressed {
            return Color(nsColor: .controlAccentColor).opacity(0.16)
        }
        if isHovered {
            return Color(nsColor: .controlAccentColor).opacity(0.10)
        }
        return Color.secondary.opacity(0.05)
    }

    private func borderColor(isPressed: Bool) -> Color {
        guard isEnabled else { return Color.secondary.opacity(0.075) }
        if isPressed {
            return Color(nsColor: .controlAccentColor).opacity(0.28)
        }
        if isHovered {
            return Color(nsColor: .controlAccentColor).opacity(0.20)
        }
        return Color.secondary.opacity(0.10)
    }
}

private struct ApplicationGlobalAgentShortcutRow: View {
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let application: KnownApplicationPreset
    let assignment: AgentShortcutAssignment

    var body: some View {
        SettingsRuleCard(isError: enableConflictHint != nil) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Text(resolvedAgentName)
                        .font(.headline)
                        .lineLimit(1)

                    if let enableConflictHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .help(enableConflictHint)
                    }
                }
                .frame(minWidth: 120, idealWidth: 160, maxWidth: .infinity, alignment: .leading)

                shortcutSurface {
                    Text(hotkeyManager.shortcutDescription(for: assignment))
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }

                Text(isEnabledForApplication ? tr("已启用") : tr("已关闭"))
                    .font(.caption)
                    .foregroundStyle(isEnabledForApplication ? Color.accentColor : .secondary)
                    .frame(width: 54, alignment: .center)

                Button(isEnabledForApplication ? tr("停用") : tr("启用")) {
                    _ = hotkeyManager.setGlobalAgentEnabled(!isEnabledForApplication, agentID: assignment.agentID, for: application)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!isEnabledForApplication && enableConflictHint != nil)
            }
        }
    }

    private var resolvedAgentName: String {
        let rawName = agentManager.agents.first(where: { $0.id == assignment.agentID })?.name ?? ""
        let trimmedName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? tr("未命名 Agent") : trimmedName
    }

    private var isEnabledForApplication: Bool {
        hotkeyManager.isGlobalAgentEnabled(assignment.agentID, for: application)
    }

    private var enableConflictHint: String? {
        hotkeyManager.globalAgentConflictHint(agentID: assignment.agentID, for: application)
    }

    @ViewBuilder
    private func shortcutSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

private struct ApplicationAgentShortcutRuleRow: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: AgentShortcutAssignment
    let selectableAgents: [AIAgent]
    let onDelete: () -> Void

    private enum Layout {
        static let modePickerWidth: CGFloat = 92
        static let shortcutControlWidth: CGFloat = 160
        static let shortcutControlHeight: CGFloat = 30
    }

    var body: some View {
        SettingsRuleCard(isError: hasRowIssue) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Picker(tr("调用 Agent"), selection: selectedAgentBinding) {
                        ForEach(selectableAgents) { agent in
                            Text(agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("未命名 Agent") : agent.name)
                                .tag(agent.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(minWidth: 140, idealWidth: 180, maxWidth: .infinity, alignment: .leading)

                    if let rowIssueHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(hasShortcutConflict ? .red : .orange)
                            .help(rowIssueHint)
                    }
                }
                .frame(minWidth: 150, idealWidth: 190, maxWidth: .infinity, alignment: .leading)

                Picker(tr("触发键"), selection: modeBinding) {
                    Text("Fn").tag(ShortcutMode.fnKey)
                        .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                    Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: Layout.modePickerWidth)

                if assignment.mode == .keyboardShortcut {
                    shortcutRecorderSurface {
                        KeyboardShortcuts.Recorder(
                            for: hotkeyManager.keyboardShortcutName(for: assignment),
                            onChange: { shortcut in
                                hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                            }
                        )
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                } else {
                    shortcutRecorderSurface {
                        Text(tr("Fn 单键"))
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var selectedAgentBinding: Binding<UUID> {
        Binding(
            get: { assignment.agentID },
            set: { hotkeyManager.updateAgentShortcut(assignment.id, agentID: $0) }
        )
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateAgentShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var shortcutConflictHint: String? {
        hotkeyManager.shortcutConflictHint(for: assignment)
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    private var rowIssueHint: String? {
        shortcutConflictHint ?? (assignment.mode == .fnKey ? hotkeyManager.fnUsageHint(for: assignment) : nil)
    }

    private var hasRowIssue: Bool {
        rowIssueHint != nil
    }

    @ViewBuilder
    private func shortcutRecorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 4)
            .frame(width: Layout.shortcutControlWidth, height: Layout.shortcutControlHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.46) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

private struct ApplicationGlobalWorkflowShortcutRow: View {
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let application: KnownApplicationPreset
    let assignment: WorkflowShortcutAssignment

    var body: some View {
        SettingsRuleCard(isError: enableConflictHint != nil) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Text(resolvedWorkflowName)
                        .font(.headline)
                        .lineLimit(1)

                    if let enableConflictHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .help(enableConflictHint)
                    }
                }
                .frame(minWidth: 120, idealWidth: 160, maxWidth: .infinity, alignment: .leading)

                shortcutSurface {
                    Text(hotkeyManager.shortcutDescription(for: assignment))
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }

                Text(isEnabledForApplication ? tr("已启用") : tr("已关闭"))
                    .font(.caption)
                    .foregroundStyle(isEnabledForApplication ? Color.accentColor : .secondary)
                    .frame(width: 54, alignment: .center)

                Button(isEnabledForApplication ? tr("停用") : tr("启用")) {
                    _ = hotkeyManager.setGlobalWorkflowEnabled(!isEnabledForApplication, workflowID: assignment.workflowID, for: application)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!isEnabledForApplication && enableConflictHint != nil)
            }
        }
    }

    private var resolvedWorkflowName: String {
        let rawName = customWorkflowManager.workflows.first(where: { $0.id == assignment.workflowID })?.resolvedName ?? ""
        return rawName.isEmpty ? tr("未命名工作流") : rawName
    }

    private var isEnabledForApplication: Bool {
        hotkeyManager.isGlobalWorkflowEnabled(assignment.workflowID, for: application)
    }

    private var enableConflictHint: String? {
        hotkeyManager.globalWorkflowConflictHint(workflowID: assignment.workflowID, for: application)
    }

    @ViewBuilder
    private func shortcutSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

private struct ApplicationWorkflowShortcutRuleRow: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: WorkflowShortcutAssignment
    let selectableWorkflows: [CustomWorkflow]
    let onDelete: () -> Void

    private enum Layout {
        static let modePickerWidth: CGFloat = 92
        static let shortcutControlWidth: CGFloat = 160
        static let shortcutControlHeight: CGFloat = 30
    }

    var body: some View {
        SettingsRuleCard(isError: hasRowIssue) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Picker(tr("调用工作流"), selection: selectedWorkflowBinding) {
                        ForEach(selectableWorkflows) { workflow in
                            Text(workflow.resolvedName)
                                .tag(workflow.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(minWidth: 140, idealWidth: 180, maxWidth: .infinity, alignment: .leading)

                    if let rowIssueHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(hasShortcutConflict ? .red : .orange)
                            .help(rowIssueHint)
                    }
                }
                .frame(minWidth: 150, idealWidth: 190, maxWidth: .infinity, alignment: .leading)

                Picker(tr("触发键"), selection: modeBinding) {
                    Text("Fn").tag(ShortcutMode.fnKey)
                        .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                    Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: Layout.modePickerWidth)

                if assignment.mode == .keyboardShortcut {
                    shortcutRecorderSurface {
                        KeyboardShortcuts.Recorder(
                            for: hotkeyManager.keyboardShortcutName(for: assignment),
                            onChange: { shortcut in
                                hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                            }
                        )
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                } else {
                    shortcutRecorderSurface {
                        Text(tr("Fn 单键"))
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var selectedWorkflowBinding: Binding<UUID> {
        Binding(
            get: { assignment.workflowID },
            set: { hotkeyManager.updateWorkflowShortcut(assignment.id, workflowID: $0) }
        )
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateWorkflowShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var shortcutConflictHint: String? {
        hotkeyManager.shortcutConflictHint(for: assignment)
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    private var rowIssueHint: String? {
        shortcutConflictHint ?? (assignment.mode == .fnKey ? hotkeyManager.fnUsageHint(for: assignment) : nil)
    }

    private var hasRowIssue: Bool {
        rowIssueHint != nil
    }

    @ViewBuilder
    private func shortcutRecorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 4)
            .frame(width: Layout.shortcutControlWidth, height: Layout.shortcutControlHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.46) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

private struct AgentGlobalShortcutRuleRow: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: AgentShortcutAssignment
    let onDelete: () -> Void

    private enum Layout {
        static let modePickerWidth: CGFloat = 92
        static let shortcutControlWidth: CGFloat = 160
        static let shortcutControlHeight: CGFloat = 30
    }

    var body: some View {
        SettingsRuleCard(isError: hasRowIssue) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Text(tr("全局快捷键"))
                        .font(.headline)
                        .lineLimit(1)

                    if let rowIssueHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(hasShortcutConflict ? .red : .orange)
                            .help(rowIssueHint)
                    }
                }
                .frame(minWidth: 150, idealWidth: 190, maxWidth: .infinity, alignment: .leading)

                Picker(tr("触发键"), selection: modeBinding) {
                    Text("Fn").tag(ShortcutMode.fnKey)
                        .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                    Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: Layout.modePickerWidth)

                if assignment.mode == .keyboardShortcut {
                    shortcutRecorderSurface {
                        KeyboardShortcuts.Recorder(
                            for: hotkeyManager.keyboardShortcutName(for: assignment),
                            onChange: { shortcut in
                                hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                            }
                        )
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                } else {
                    shortcutRecorderSurface {
                        Text(tr("Fn 单键"))
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateAgentShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var shortcutConflictHint: String? {
        hotkeyManager.shortcutConflictHint(for: assignment)
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    private var rowIssueHint: String? {
        shortcutConflictHint ?? (assignment.mode == .fnKey ? hotkeyManager.fnUsageHint(for: assignment) : nil)
    }

    private var hasRowIssue: Bool {
        rowIssueHint != nil
    }

    @ViewBuilder
    private func shortcutRecorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 4)
            .frame(width: Layout.shortcutControlWidth, height: Layout.shortcutControlHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.46) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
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

private struct ServiceConfigurationDetailView: View {
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @Binding var service: AIServiceConfig

    let onDelete: () -> Void

    var body: some View {
        Form {
            Section(tr("供应商状态")) {
                Toggle(tr("启用此供应商"), isOn: enabledBinding)

                HStack {
                    LabeledContent(tr("供应商类型")) {
                        Text(service.providerKind.rawValue)
                    }
                    Spacer()
                    Text(tr("优先级 \(service.displayPriority)"))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Text(tr("在左侧列表中拖拽即可调整优先级。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("删除当前供应商"), role: .destructive, action: onDelete)
                }
            }

            Section(tr("基础配置")) {
                TextField(tr("显示名称"), text: $service.displayName)
                TextField("Base URL", text: $service.baseURL)
                CredentialEditor(title: "API Key", reference: service.credential, endpoint: service.endpointURLString) { value in
                    try await serviceRegistry.setAPIKey(value, for: service.id)
                }
                TextField("Model", text: $service.model)
                ProviderConnectionTest(service: service)
            }

            Section(tr("请求头与能力")) {
                TextField(tr("Header 名称"), text: $service.apiKeyHeaderName)
                TextField(tr("Header 前缀"), text: $service.apiKeyPrefix)
                Toggle("Structured Output", isOn: $service.supportsStructuredOutput)
                Toggle(tr("流式输出"), isOn: $service.streamResponses)
            }

            Section {
                if service.modelParameters.isEmpty {
                    Text(tr("当前供应商尚未配置任何模型参数模板。请求时只会发送基础字段；你可以在这里新增 temperature、max_tokens 或其他自定义参数。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(service.modelParameters) { parameter in
                            ServiceModelParameterDefinitionRow(parameter: $service.modelParameters.element(parameter)) {
                                service.modelParameters.removeAll { $0.id == parameter.id }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .listRowSeparator(.hidden)
                }
            } header: {
                SettingsSectionActionHeader(
                    title: tr("模型参数模板"),
                    buttonHelp: tr("新增模型参数"),
                    disabledButtonHelp: tr("可继续新增模型参数"),
                    isButtonEnabled: true
                ) {
                    service.modelParameters.append(
                        AIModelParameterDefinition(
                            key: "top_p",
                            displayName: "Top P",
                            valueType: .double,
                            defaultEnabled: false,
                            doubleValue: 1.0
                        )
                    )
                }
            }

            Section(tr("Endpoint 预览")) {
                Text(service.endpointURLString.isEmpty ? tr("未填写") : service.endpointURLString)
                    .textSelection(.enabled)
                    .foregroundStyle(.secondary)

                if service.providerKind == .cliProxyAPI {
                    Text(tr("CLIProxyAPI 建议 Base URL 填 http://127.0.0.1:8317/v1，并把 Model 设置为 /v1/models 返回的真实模型名；若遇到 400，可先关闭 Structured Output。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { service.isEnabled },
            set: { newValue in
                serviceRegistry.setEnabled(newValue, for: service.id)
            }
        )
    }
}

private struct ServiceModelParameterDefinitionRow: View {
    @Binding var parameter: AIModelParameterDefinition
    let onDelete: () -> Void

    var body: some View {
        SettingsRuleCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    TextField(tr("显示名称"), text: $parameter.displayName)
                        .frame(minWidth: 120, idealWidth: 160, maxWidth: .infinity, alignment: .leading)

                    TextField(tr("参数 key"), text: $parameter.key)
                        .frame(minWidth: 160, idealWidth: 220, maxWidth: .infinity, alignment: .leading)

                    Picker(tr("类型"), selection: $parameter.valueType) {
                        ForEach(AIModelParameterValueType.allCases) { valueType in
                            Text(valueType.displayName).tag(valueType)
                        }
                    }
                    .frame(width: 88)

                    Toggle(tr("默认启用"), isOn: $parameter.defaultEnabled)
                        .toggleStyle(.checkbox)
                        .frame(width: 90, alignment: .leading)

                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                }

                HStack(spacing: 10) {
                    Text(tr("默认值"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .leading)

                    parameterValueEditor
                }

                if AIModelParameterDefinition.reservedRequestKeys.contains(parameter.sanitizedKey.lowercased()) {
                    Text(tr("该参数 key 会覆盖系统保留字段，当前不会写入请求体。建议改成 temperature、max_tokens、top_p 等实际模型参数名。"))
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    @ViewBuilder
    private var parameterValueEditor: some View {
        switch parameter.valueType {
        case .double:
            TextField(tr("默认小数值"), value: $parameter.doubleValue, format: .number)
                .textFieldStyle(.roundedBorder)
        case .integer:
            TextField(tr("默认整数值"), value: $parameter.integerValue, format: .number)
                .textFieldStyle(.roundedBorder)
        case .string:
            TextField(tr("默认文本值"), text: $parameter.stringValue)
                .textFieldStyle(.roundedBorder)
        case .boolean:
            Toggle(parameter.boolValue ? "true" : "false", isOn: $parameter.boolValue)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}

private struct AgentServiceBindingsSplitView: View {
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @Binding var agent: AIAgent

    @ViewState private var selectedServiceID: UUID?
    @ViewState private var hoveredServiceID: UUID?

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                HStack(spacing: SettingsSidebarMetrics.controlRowSpacing) {
                    Button {
                        includeAllServices()
                    } label: {
                        Label(tr("全部启用"), systemImage: "arrow.counterclockwise")
                    }
                    .disabled(agent.excludedServiceIDs.isEmpty)

                    Spacer()

                    Text(tr("参与中 \(includedEnabledServicesCount)/\(enabledServices.count)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                if sidebarItems.isEmpty {
                    SettingsEmptyStateView(
                        title: tr("暂无已启用供应商"),
                        systemImage: "shippingbox",
                        message: tr("当前没有可用的已启用供应商。你可以先去供应商页启用供应商，再回到这里为各供应商配置参数覆盖。")
                    )
                } else {
                    List {
                        ForEach(sidebarItems) { item in
                            sidebarRow(for: item)
                        }
                    }
                }
            }
            .frame(minWidth: 250, idealWidth: 270, maxWidth: 310)

            Group {
                if let selectedService {
                    AgentServiceDetailView(
                        service: selectedService,
                        binding: bindingForService(selectedService),
                        isIncluded: agent.isServiceIncluded(selectedService.id),
                        includedServiceCount: includedEnabledServicesCount,
                        onToggleInclusion: {
                            toggleInclusion(for: selectedService)
                        },
                        onKeepOnly: {
                            keepOnly(selectedService)
                        }
                    )
                } else {
                    SettingsEmptyStateView(
                        title: tr("请选择已启用供应商"),
                        systemImage: "sidebar.left",
                        message: tr("默认情况下，所有已启用供应商都会参与当前 Agent 的请求。左侧选择一个供应商后，可在右侧配置参数覆盖、解绑该供应商，或仅保留当前供应商。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .frame(minHeight: 340)
        .onAppear {
            normalizeServiceBindings()
            synchronizeSelectedBinding()
        }
        .onChange(of: serviceRegistry.services) { _ in
            normalizeServiceBindings()
            synchronizeSelectedBinding()
        }
        .onChange(of: agent.serviceBindings) { _ in
            synchronizeSelectedBinding()
        }
        .onChange(of: agent.excludedServiceIDs) { _ in
            synchronizeSelectedBinding()
        }
    }

    @ViewBuilder
    private func sidebarRow(for item: AgentServiceSidebarItem) -> some View {
        let isSelected = selectedServiceID == item.serviceID
        let isHovered = hoveredServiceID == item.serviceID
        SettingsSidebarSelectableContainer(isSelected: isSelected, isHovered: isHovered) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(item.title)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(item.trailingBadgeText)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(item.isIncluded ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.10))
                        )
                        .foregroundStyle(item.isIncluded ? Color.accentColor : .secondary)
                }

                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selectedServiceID = item.serviceID
        }
        .onHover { hovering in
            if hovering {
                hoveredServiceID = item.serviceID
            } else if hoveredServiceID == item.serviceID {
                hoveredServiceID = nil
            }
        }
    }

    private var enabledServices: [AIServiceConfig] {
        serviceRegistry.enabledServices
    }

    private var includedEnabledServicesCount: Int {
        enabledServices.filter { agent.isServiceIncluded($0.id) }.count
    }

    private var sidebarItems: [AgentServiceSidebarItem] {
        enabledServices.map { service in
            let existingBinding = existingBinding(for: service.id)
            let parameterCount = existingBinding?.parameterOverrides.count ?? service.modelParameters.count
            return AgentServiceSidebarItem(
                serviceID: service.id,
                title: service.displayName,
                subtitle: parameterCount == 0 ? tr("暂无参数模板") : tr("\(parameterCount) 项参数模板"),
                trailingBadgeText: agent.isServiceIncluded(service.id) ? tr("参与中") : tr("已解绑"),
                isIncluded: agent.isServiceIncluded(service.id)
            )
        }
    }

    private var selectedService: AIServiceConfig? {
        guard let selectedServiceID else { return nil }
        return enabledServices.first(where: { $0.id == selectedServiceID })
    }

    private func bindingForService(_ service: AIServiceConfig) -> Binding<AgentServiceBinding> {
        Binding(
            get: {
                existingBinding(for: service.id) ??
                    AgentServiceBinding(serviceID: service.id, parameterOverrides: overridesSeed(for: service))
            },
            set: { newValue in
                let normalizedBinding = normalizeBinding(newValue, for: service)
                if let index = agent.serviceBindings.firstIndex(where: { $0.serviceID == service.id }) {
                    agent.serviceBindings[index] = normalizedBinding
                } else {
                    agent.serviceBindings.append(normalizedBinding)
                }
            }
        )
    }

    private func existingBinding(for serviceID: UUID) -> AgentServiceBinding? {
        agent.serviceBindings.first(where: { $0.serviceID == serviceID })
    }

    private func includeAllServices() {
        agent.excludedServiceIDs.removeAll()
    }

    private func toggleInclusion(for service: AIServiceConfig) {
        if agent.isServiceIncluded(service.id) {
            if !agent.excludedServiceIDs.contains(service.id) {
                agent.excludedServiceIDs.append(service.id)
            }
        } else {
            agent.excludedServiceIDs.removeAll { $0 == service.id }
        }
        normalizeExcludedServiceIDs()
    }

    private func keepOnly(_ service: AIServiceConfig) {
        let enabledServiceIDs = Set(enabledServices.map(\.id))
        agent.excludedServiceIDs = Array(enabledServiceIDs.subtracting([service.id])).sorted { lhs, rhs in
            lhs.uuidString < rhs.uuidString
        }
    }

    private func synchronizeSelectedBinding() {
        if let selectedServiceID,
           sidebarItems.contains(where: { $0.serviceID == selectedServiceID }) {
            return
        }
        selectedServiceID = sidebarItems.first?.serviceID
    }

    private func normalizeServiceBindings() {
        let servicesByID = Dictionary(uniqueKeysWithValues: serviceRegistry.services.map { ($0.id, $0) })
        var seenServiceIDs = Set<UUID>()
        let normalized = agent.serviceBindings.compactMap { binding -> AgentServiceBinding? in
            guard let resolvedService = servicesByID[binding.serviceID] else { return nil }
            guard seenServiceIDs.insert(binding.serviceID).inserted else { return nil }
            return normalizeBinding(binding, for: resolvedService)
        }

        if normalized != agent.serviceBindings {
            agent.serviceBindings = normalized
        }
    }

    private func normalizeExcludedServiceIDs() {
        let knownServiceIDs = Set(serviceRegistry.services.map(\.id))
        var seenServiceIDs = Set<UUID>()
        let normalized = agent.excludedServiceIDs.filter { serviceID in
            knownServiceIDs.contains(serviceID) && seenServiceIDs.insert(serviceID).inserted
        }
        if normalized != agent.excludedServiceIDs {
            agent.excludedServiceIDs = normalized
        }
    }

    private func normalizeBinding(_ binding: AgentServiceBinding, for service: AIServiceConfig) -> AgentServiceBinding {
        let overridesByParameterID = Dictionary(uniqueKeysWithValues: binding.parameterOverrides.map { ($0.parameterID, $0) })
        let mergedOverrides = service.modelParameters.map { definition in
            overridesByParameterID[definition.id] ?? seededOverride(for: definition)
        }
        return AgentServiceBinding(serviceID: service.id, parameterOverrides: mergedOverrides)
    }

    private func overridesSeed(for service: AIServiceConfig) -> [AgentServiceParameterOverride] {
        service.modelParameters.map(seededOverride(for:))
    }

    private func seededOverride(for definition: AIModelParameterDefinition) -> AgentServiceParameterOverride {
        let key = definition.sanitizedKey.lowercased()
        switch key {
        case "temperature":
            return .init(
                parameterID: definition.id,
                isEnabled: agent.temperatureEnabled,
                doubleValue: agent.temperature,
                integerValue: definition.integerValue,
                stringValue: definition.stringValue,
                boolValue: definition.boolValue
            )
        case "max_tokens":
            return .init(
                parameterID: definition.id,
                isEnabled: agent.maxTokensEnabled,
                doubleValue: definition.doubleValue,
                integerValue: agent.maxTokens,
                stringValue: definition.stringValue,
                boolValue: definition.boolValue
            )
        default:
            return .fromDefinition(definition)
        }
    }
}

private struct AgentServiceSidebarItem: Identifiable {
    let serviceID: UUID
    let title: String
    let subtitle: String
    let trailingBadgeText: String
    let isIncluded: Bool

    var id: UUID { serviceID }
}

private struct AgentServiceDetailView: View {
    let service: AIServiceConfig
    @Binding var binding: AgentServiceBinding
    let isIncluded: Bool
    let includedServiceCount: Int
    let onToggleInclusion: () -> Void
    let onKeepOnly: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SettingsRuleCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(service.displayName)
                                .font(.headline)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(statusDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .center, spacing: 8) {
                                    actionButtons
                                    Spacer(minLength: 0)
                                    participationBadge
                                }

                                VStack(alignment: .leading, spacing: 8) {
                                    participationBadge
                                    actionButtons
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if service.modelParameters.isEmpty {
                        SettingsEmptyStateView(
                            title: tr("暂无参数模板"),
                            systemImage: "slider.horizontal.3",
                            message: tr("当前供应商还没有配置模型参数模板。你可以先去供应商页为该供应商补充参数模板。")
                        )
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(service.modelParameters) { definition in
                                SettingsRuleCard {
                                    AgentServiceParameterOverrideRow(
                                        definition: definition,
                                        override: overrideBinding(for: definition)
                                    )
                                }
                            }
                        }
                    }
                }
                .frame(width: max(geometry.size.width - 2, 0), alignment: .leading)
                .padding(.horizontal, 2)
                .padding(.vertical, 1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var statusDescription: String {
        if isIncluded {
            return tr("该供应商当前会参与此 Agent 的请求。你可以直接在下方配置参数覆盖；如果只想保留当前供应商，也可以使用“仅保留此供应商”。")
        }
        return tr("该供应商当前已从此 Agent 的请求范围中解绑，不会参与实际调用；下方参数覆盖会继续保留，重新启用后立即生效。")
    }

    private var actionButtons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                inclusionButton
                keepOnlyButton
            }

            VStack(alignment: .leading, spacing: 8) {
                inclusionButton
                keepOnlyButton
            }
        }
    }

    private var inclusionButton: some View {
        Button(isIncluded ? tr("解绑此供应商") : tr("重新启用")) {
            onToggleInclusion()
        }
        .controlSize(.small)
    }

    private var keepOnlyButton: some View {
        Button(tr("仅保留此供应商")) {
            onKeepOnly()
        }
        .controlSize(.small)
        .disabled(isIncluded && includedServiceCount == 1)
    }

    private var participationBadge: some View {
        statusBadge(
            text: isIncluded ? tr("参与请求") : tr("已解绑"),
            tint: isIncluded ? .accentColor : .secondary
        )
    }

    private func statusBadge(text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(tint.opacity(0.10))
            )
            .foregroundStyle(tint)
    }

    private func overrideBinding(for definition: AIModelParameterDefinition) -> Binding<AgentServiceParameterOverride> {
        $binding.parameterOverrides.element(AgentServiceParameterOverride.fromDefinition(definition))
    }
}

private struct AgentServiceParameterOverrideRow: View {
    let definition: AIModelParameterDefinition
    @Binding var override: AgentServiceParameterOverride

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 10) {
                titleToggle
                    .frame(minWidth: 120, idealWidth: 180, maxWidth: .infinity, alignment: .leading)

                parameterValueEditor
                    .disabled(!override.isEnabled)
                    .opacity(override.isEnabled ? 1 : 0.55)
                    .frame(
                        minWidth: valueEditorMinWidth,
                        idealWidth: valueEditorIdealWidth,
                        maxWidth: valueEditorMaxWidth,
                        alignment: .trailing
                    )
            }

            VStack(alignment: .leading, spacing: 10) {
                titleToggle
                parameterValueEditor
                    .disabled(!override.isEnabled)
                    .opacity(override.isEnabled ? 1 : 0.55)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var titleToggle: some View {
        Toggle(isOn: $override.isEnabled) {
            VStack(alignment: .leading, spacing: 2) {
                Text(definition.effectiveDisplayName)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(definition.sanitizedKey)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.checkbox)
    }

    private var valueEditorMinWidth: CGFloat {
        definition.valueType == .boolean ? 48 : 110
    }

    private var valueEditorIdealWidth: CGFloat {
        definition.valueType == .boolean ? 48 : 136
    }

    private var valueEditorMaxWidth: CGFloat {
        definition.valueType == .boolean ? 48 : 156
    }

    @ViewBuilder
    private var parameterValueEditor: some View {
        switch definition.valueType {
        case .double:
            TextField(tr("数值"), value: $override.doubleValue, format: .number)
                .textFieldStyle(.roundedBorder)
        case .integer:
            TextField(tr("整数"), value: $override.integerValue, format: .number)
                .textFieldStyle(.roundedBorder)
        case .string:
            TextField(tr("文本"), text: $override.stringValue)
                .textFieldStyle(.roundedBorder)
        case .boolean:
            Toggle("", isOn: $override.boolValue)
                .labelsHidden()
                .toggleStyle(.switch)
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

private struct SettingsEmptyStateView: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 26))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HistorySettingsTab: View {
    @EnvironmentObject private var historyStore: HistoryStore
    @ViewState private var selectedHistoryID: UUID?
    @ViewState private var searchText = ""
    @ViewState private var hoveredHistoryID: UUID?
    @ViewState private var confirmClear = false

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                HStack(spacing: SettingsSidebarMetrics.controlRowSpacing) {
                    Button(tr("清空全部")) { confirmClear = true }
                        .disabled(historyStore.items.isEmpty)
                        .alert(tr("永久删除全部历史记录？"), isPresented: $confirmClear) {
                            Button(tr("清空全部"), role: .destructive) {
                                historyStore.clear()
                                selectedHistoryID = nil
                            }
                            Button(tr("取消"), role: .cancel) {}
                        }

                    Spacer()

                    Button(role: .destructive) {
                        removeSelectedHistory()
                    } label: {
                        Label(tr("删除"), systemImage: "trash")
                    }
                    .disabled(selectedHistory == nil)
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                VStack(alignment: .leading, spacing: 5) {
                    Toggle(tr("保存本机历史"), isOn: $historyStore.isRecording)
                        .toggleStyle(.switch)
                    Text(historyStore.isRecording
                         ? tr("保存最近 100 条原文与结果。工作台不记录。")
                         : tr("不保存新记录。已有内容会保留，直至你手动删除。"))
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                SettingsSidebarSearchField(
                    placeholder: tr("搜索应用、Agent、原文或结果"),
                    text: $searchText
                )

                List {
                    ForEach(filteredItems) { item in
                        SettingsSidebarSelectableContainer(
                            isSelected: selectedHistoryID == item.id,
                            isHovered: hoveredHistoryID == item.id
                        ) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("\(item.agentName) · \(item.applicationName)")
                                        .font(.headline)
                                    Spacer()
                                    Text(item.createdAt.formatted(date: .numeric, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(item.sourceText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                Text(item.outputText)
                                    .font(.callout)
                                    .lineLimit(2)
                            }
                            .padding(.vertical, 2)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedHistoryID = item.id
                        }
                        .onHover { hovering in
                            if hovering {
                                hoveredHistoryID = item.id
                            } else if hoveredHistoryID == item.id {
                                hoveredHistoryID = nil
                            }
                        }
                    }
                }
                .overlay {
                    if filteredItems.isEmpty {
                        SettingsEmptyStateView(
                            title: historyStore.items.isEmpty ? tr("暂无历史记录") : tr("没有匹配的历史记录"),
                            systemImage: historyStore.items.isEmpty ? "clock.arrow.circlepath" : "magnifyingglass",
                            message: historyStore.items.isEmpty
                                ? (historyStore.isRecording
                                   ? tr("通过其他应用选区成功运行的 Agent 和工作流会记录在这里。")
                                   : tr("开启本机历史后，可在这里搜索选区和结果，并在菜单栏查看使用趋势。"))
                                : tr("请尝试调整搜索关键词。")
                        )
                    }
                }
            }
            .frame(minWidth: 300, idealWidth: 320, maxWidth: 360)

            Group {
                if let selectedHistory {
                    HistoryRecordDetailView(
                        item: selectedHistory,
                        onCopySource: { copyToPasteboard(selectedHistory.sourceText) },
                        onCopyOutput: { copyToPasteboard(selectedHistory.outputText) },
                        onDelete: removeSelectedHistory
                    )
                } else {
                    SettingsEmptyStateView(
                        title: tr("请选择历史记录"),
                        systemImage: "sidebar.left",
                        message: tr("左侧选择一条历史记录后，可在右侧查看完整输出、来源文本、服务信息和处理说明。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            if selectedHistoryID == nil {
                selectedHistoryID = historyStore.items.first?.id
            }
        }
        .onChange(of: historyStore.items) { items in
            if items.contains(where: { $0.id == selectedHistoryID }) {
                return
            }
            selectedHistoryID = filteredItems.first?.id
        }
        .onChange(of: searchText) { _ in
            synchronizeSelectedHistory()
        }
    }

    private var filteredItems: [HistoryRecord] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return historyStore.items }
        return historyStore.items.filter { item in
            item.applicationName.localizedCaseInsensitiveContains(query) ||
            item.agentName.localizedCaseInsensitiveContains(query) ||
            item.serviceName.localizedCaseInsensitiveContains(query) ||
            item.sourceText.localizedCaseInsensitiveContains(query) ||
            item.outputText.localizedCaseInsensitiveContains(query) ||
            item.notes.localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedHistory: HistoryRecord? {
        guard let selectedHistoryID else { return nil }
        return historyStore.items.first(where: { $0.id == selectedHistoryID })
    }

    private func removeSelectedHistory() {
        guard let selectedHistory else { return }
        historyStore.delete(selectedHistory)
        selectedHistoryID = filteredItems.first?.id
    }

    private func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func synchronizeSelectedHistory() {
        guard filteredItems.contains(where: { $0.id == selectedHistoryID }) else {
            selectedHistoryID = filteredItems.first?.id
            return
        }
    }
}

private struct HistoryRecordDetailView: View {
    let item: HistoryRecord
    let onCopySource: () -> Void
    let onCopyOutput: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Form {
            Section(tr("记录信息")) {
                LabeledContent(tr("时间")) {
                    Text(item.createdAt.formatted(date: .abbreviated, time: .standard))
                }
                LabeledContent(tr("应用")) {
                    Text(item.applicationName)
                }
                LabeledContent("Bundle Identifier") {
                    Text(item.bundleIdentifier)
                        .textSelection(.enabled)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Agent") {
                    Text(item.agentName)
                }
                LabeledContent(tr("服务")) {
                    Text(item.serviceName)
                }
                LabeledContent(tr("语言")) {
                    Text(item.detectedLanguage)
                }
                LabeledContent(tr("自动写回")) {
                    Text(item.autoApplied ? tr("是") : tr("否"))
                }
                if !item.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    LabeledContent(tr("备注")) {
                        Text(item.notes)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }

            Section(tr("原文")) {
                ScrollView {
                    Text(item.sourceText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(minHeight: 120)

                HStack {
                    Spacer()
                    Button(tr("复制原文"), action: onCopySource)
                }
            }

            Section(tr("结果")) {
                ScrollView {
                    Text(item.outputText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(minHeight: 180)

                HStack {
                    Button(tr("复制结果"), action: onCopyOutput)
                    Spacer()
                    Button(tr("删除这条记录"), role: .destructive, action: onDelete)
                }
            }
        }
        .formStyle(.grouped)
    }
}
