import SwiftUI
import UniformTypeIdentifiers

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
