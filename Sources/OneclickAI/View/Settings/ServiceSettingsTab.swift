import SwiftUI

struct ServiceSettingsTab: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @ViewState private var showingProviders = false
    @ViewState private var confirmReset = false
    @ViewState private var confirmDelete = false

    var body: some View {
        VStack(spacing: 0) {
            if let service = selectedService {
                SettingsPageHeader(.services) {
                    providerSelector(service)
                } actions: {
                    actions
                }
                ServiceConfigurationDetailView(service: binding(for: service))
                    .id(service.id)
            } else {
                SettingsPageHeader(.services) { actions }
                SettingsEmptyStateView(
                    title: tr("暂无供应商配置"), systemImage: "network",
                    message: tr("点「新增供应商」添加预置或自定义接口。")
                )
            }
        }
        .modifier(CredentialStatus(store: serviceRegistry))
        .alert(tr("删除当前供应商？"), isPresented: $confirmDelete) {
            Button(tr("删除"), role: .destructive) {
                guard let service = selectedService else { return }
                Task { await serviceRegistry.delete(service) }
            }
            Button(tr("取消"), role: .cancel) {}
        } message: {
            Text(tr("同时移除本机钥匙串中为该配置保存的 API Key。"))
        }
        .alert(tr("恢复供应商预置？"), isPresented: $confirmReset) {
            Button(tr("恢复预置"), role: .destructive) {
                Task { await serviceRegistry.resetToDefaults() }
            }
            Button(tr("取消"), role: .cancel) {}
        } message: {
            Text(tr("将移除自定义供应商、连接参数和 API Key，并关闭全部供应商。"))
        }
        .onAppear { reconcileSelection() }
        .onChange(of: serviceRegistry.services.map(\.id)) { _ in reconcileSelection() }
    }

    private func providerSelector(_ service: AIServiceConfig) -> some View {
        Button { showingProviders = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "server.rack")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.settingsAccent)
                Text(ProviderSettingsList.name(of: service))
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.settingsMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("f", modifiers: .command)
        .help(tr("切换供应商或调整优先级 (⌘F)"))
        .popover(isPresented: $showingProviders, arrowEdge: .bottom) {
            ProviderPicker(selectedID: service.id) { id in
                showingProviders = false
                appState.selectedProviderSettingsID = id
            }
        }
    }

    @ViewBuilder private var actions: some View {
        Menu {
            Button(tr("自定义兼容接口")) { addService(.custom) }
            Divider()
            ForEach(AIProviderKind.presets.sorted { $0.rawValue < $1.rawValue }) { kind in
                Button(kind.rawValue) { addService(kind) }
            }
        } label: {
            Label(tr("新增供应商"), systemImage: "plus")
        }
        .menuStyle(.button)
        .fixedSize()
        Menu {
            Button(tr("删除当前供应商"), role: .destructive) { confirmDelete = true }
                .disabled(selectedService == nil)
            Divider()
            Button(tr("恢复默认预置"), role: .destructive) { confirmReset = true }
        } label: {
            Label(tr("更多"), systemImage: "ellipsis.circle")
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .labelStyle(.iconOnly)
        .fixedSize()
        .help(tr("更多"))
    }

    private var selectedService: AIServiceConfig? {
        let services = serviceRegistry.services
        return services.first(where: { $0.id == appState.selectedProviderSettingsID }) ?? services.first
    }

    private func reconcileSelection() {
        if appState.selectedProviderSettingsID != selectedService?.id {
            appState.selectedProviderSettingsID = selectedService?.id
        }
    }

    private func binding(for service: AIServiceConfig) -> Binding<AIServiceConfig> {
        Binding(
            get: { serviceRegistry.services.first { $0.id == service.id } ?? service },
            set: { serviceRegistry.update($0) }
        )
    }

    private func addService(_ kind: AIProviderKind) {
        appState.selectedProviderSettingsID = serviceRegistry.addService(kind: kind).id
    }
}

/// Searching does not switch the editor until the user explicitly chooses
/// a result. Esc can therefore dismiss the picker without discarding a key.
struct ProviderSettingsList {
    let services: [AIServiceConfig]
    let isFiltering: Bool

    init(_ providers: [AIServiceConfig], search: String) {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        isFiltering = !query.isEmpty
        services = query.isEmpty ? providers : providers.filter { service in
            service.displayName.localizedCaseInsensitiveContains(query) ||
            service.providerKind.rawValue.localizedCaseInsensitiveContains(query) ||
            service.providerKind.searchAliases.localizedCaseInsensitiveContains(query) ||
            service.model.localizedCaseInsensitiveContains(query) ||
            service.baseURL.localizedCaseInsensitiveContains(query)
        }
    }

    func highlightedID(_ id: UUID?, movingBy offset: Int = 0) -> UUID? {
        guard !services.isEmpty else { return nil }
        let index = services.firstIndex(where: { $0.id == id }) ?? 0
        return services[min(max(index + offset, 0), services.count - 1)].id
    }

    static func name(of service: AIServiceConfig) -> String {
        let trimmed = service.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? service.providerKind.rawValue : trimmed
    }
}

private struct ProviderPicker: View {
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    let selectedID: UUID
    let choose: (UUID) -> Void
    @ViewState private var query = ""
    @ViewState private var cursor: UUID?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let list = ProviderSettingsList(serviceRegistry.services, search: query)
        let active = list.highlightedID(cursor ?? (list.isFiltering ? nil : selectedID))
        VStack(alignment: .leading, spacing: 10) {
            SettingsQueryField(
                placeholder: tr("搜索供应商名称、类型或模型"),
                changed: { query = $0; cursor = nil },
                move: { cursor = list.highlightedID(active, movingBy: $0) },
                submit: { if let active { choose(active) } },
                cancel: { dismiss() }
            )
            .frame(height: 26)
            ScrollViewReader { proxy in
                List {
                    ForEach(list.services) { service in
                        row(service, highlighted: service.id == active, canMove: !list.isFiltering)
                            .moveDisabled(list.isFiltering)
                            .id(service.id)
                    }
                    .onMove { offsets, destination in
                        guard !list.isFiltering else { return }
                        serviceRegistry.move(fromOffsets: offsets, toOffset: destination)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .onAppear { proxy.scrollTo(selectedID) }
                .onChange(of: active) { id in
                    if let id { proxy.scrollTo(id) }
                }
                .overlay {
                    if list.services.isEmpty {
                        Text(tr("没有匹配的供应商")).foregroundStyle(.secondary)
                    }
                }
            }
            Text(list.isFiltering ? tr("清空搜索后可调整优先级。") : tr("拖拽供应商可调整优先级。"))
                .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
        }
        .padding(14)
        .frame(width: 365, height: 390)
    }

    private func row(_ service: AIServiceConfig, highlighted: Bool, canMove: Bool) -> some View {
        let selected = service.id == selectedID
        return Button {
            choose(service.id)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark").foregroundStyle(Color.settingsAccent)
                    .opacity(selected ? 1 : 0).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(ProviderSettingsList.name(of: service)).font(.headline)
                    Text(service.model.isEmpty ? service.providerKind.rawValue : service.model)
                        .truncationMode(.middle).font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                }
                Spacer(minLength: 2)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(service.isEnabled ? tr("已启用") : tr("未启用"))
                        .foregroundStyle(service.isEnabled ? Color.settingsAccent : .secondary)
                    Text(tr("优先级 \(service.displayPriority)")).foregroundStyle(.secondary)
                }
                .font(.caption).fixedSize()
                if canMove {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .lineLimit(1)
            .padding(7)
            .background(highlighted ? Color.settingsSelection : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu {
            Button(tr("提高优先级")) { shift(service, by: -1) }
                .disabled(!canMove || service.priority == 0)
            Button(tr("降低优先级")) { shift(service, by: 1) }
                .disabled(!canMove || service.priority + 1 >= serviceRegistry.services.count)
        }
        .accessibilityAction(named: Text(tr("提高优先级"))) { shift(service, by: -1) }
        .accessibilityAction(named: Text(tr("降低优先级"))) { shift(service, by: 1) }
    }

    private func shift(_ service: AIServiceConfig, by offset: Int) {
        let services = serviceRegistry.services
        guard query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let index = services.firstIndex(where: { $0.id == service.id }),
              services.indices.contains(index + offset) else { return }
        serviceRegistry.move(draggedServiceID: service.id, to: services[index + offset].id)
    }
}

private struct ServiceConfigurationDetailView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @EnvironmentObject private var agentManager: AIAgentManager
    @Binding var service: AIServiceConfig

    @ViewState private var showingAgents = false
    @ViewState private var showingAdvanced = false
    @ViewState private var hasCredentialDraft = false
    @ViewState private var credentialRevision = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    configurationTitle
                    connectionFields
                }
                VStack(spacing: 0) {
                    linkedAgents
                    Color.settingsLine.frame(height: 1)
                    advanced
                }
                .padding(.horizontal, 16)
                .settingsSurface()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .textFieldStyle(.roundedBorder)
        }
    }

    private var configurationTitle: some View {
        HStack(spacing: 12) {
            Text(tr("基础配置")).font(.system(size: 14, weight: .semibold))
            Spacer()
            Text(tr("优先级 \(service.displayPriority)"))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Color.settingsMuted)
                .help(tr("切换供应商或调整优先级 (⌘F)"))
            Color.settingsLine.frame(width: 1, height: 14)
            Toggle(service.isEnabled ? tr("已启用") : tr("未启用"), isOn: Binding(
                get: { service.isEnabled },
                set: { serviceRegistry.setEnabled($0, for: service.id) }
            ))
            .toggleStyle(.switch)
            .fixedSize()
            .accessibilityLabel(tr("启用此供应商"))
        }
    }

    private var connectionFields: some View {
        VStack(alignment: .leading, spacing: 0) {
            settingsRow("API Key", symbol: "key") {
                CredentialEditor(
                    title: "API Key", reference: service.credential, endpoint: service.endpointURLString,
                    isPendingMigration: serviceRegistry.isPendingMigration(service.credential),
                    draftChanged: { hasCredentialDraft = $0 }
                ) { value in
                    let saved = try await serviceRegistry.setAPIKey(value, for: service.id)
                    // Replacing a key on the same host keeps its public reference.
                    // Discard both old responses, even if the config compares equal.
                    if saved { credentialRevision += 1 }
                    return saved
                }
            }
            Color.settingsLine.frame(height: 1)
            settingsRow(tr("模型"), symbol: "cube") {
                ModelPicker(service: $service, hasCredentialDraft: hasCredentialDraft)
                    .id(credentialRevision)
                modelGuidance
            }
            Color.settingsLine.frame(height: 1)
            settingsRow(tr("请求地址"), symbol: "link") {
                TextField("Base URL", text: $service.baseURL)
                if let issue = service.chatEndpointIssue {
                    SettingsRequestWarning(message: issue)
                } else {
                    EndpointNotice(address: service.baseURL.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            Color.settingsLine.frame(height: 1)
            ProviderConnectionTest(service: service, hasCredentialDraft: hasCredentialDraft)
                .id(credentialRevision)
        }
        .buttonStyle(SettingsActionStyle())
        .padding(.horizontal, 16)
        .settingsSurface()
    }

    private func settingsRow<Content: View>(
        _ title: String, symbol: String, @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            optionLabel(title, symbol: symbol)
                .frame(width: 140, alignment: .leading)
                .frame(minHeight: 26)
            VStack(alignment: .leading, spacing: 6, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
    }

    @ViewBuilder private var modelGuidance: some View {
        if service.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            SettingsRequestWarning(message: tr("请先在供应商设置中填写模型名称。"))
        } else if let issue = service.openAIModelIssue {
            SettingsRequestWarning(message: issue)
        }
        if service.chatEndpointIssue == nil,
           let url = try? HTTPTransport.endpoint(service.endpointURLString), OpenAIChat.isOfficial(url) {
            if service.model != AIProviderKind.openAI.defaultModel {
                Button(tr("文本翻译使用 gpt-5.4-mini")) { service.model = AIProviderKind.openAI.defaultModel }
                    .controlSize(.small)
            } else {
                Text(tr("可用于文本翻译")).font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
            }
        } else if service.providerKind == .azureOpenAI {
            Text(tr("Model 请填写 Azure 部署名称。")).font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
        }
    }

    private func optionLabel(_ title: String, symbol: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).foregroundStyle(Color.settingsMuted).frame(width: 18)
            Text(title).font(.system(size: 13, weight: .medium))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var linkedAgents: some View {
        let agents = agentManager.agents.filter { $0.isServiceIncluded(service.id) }
        let names = agents.map { $0.name.isEmpty ? tr("未命名 Agent") : $0.name }
        return DisclosureGroup(isExpanded: $showingAgents) {
            VStack(spacing: 0) {
                ForEach(agents) { agent in
                    Button {
                        // A disabled provider isn't listed in the binding editor.
                        // Never send the user to another provider's overrides.
                        if service.isEnabled {
                            appState.showSettingsAgent(agent.id, provider: service.id)
                        } else {
                            appState.showSettingsAgent(agent.id, section: .profile)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            AgentIconBadgeView(imageData: agent.iconImagePNGData, text: agent.resolvedIconText, size: 22)
                            Text(agent.name.isEmpty ? tr("未命名 Agent") : agent.name).lineLimit(1)
                            Spacer()
                            Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        } label: {
            HStack {
                optionLabel(tr("允许使用此供应商的 Agent"), symbol: "person.2").fixedSize()
                Spacer(minLength: 10)
                Text(agentManager.isDamaged ? tr("无法读取 Agent") :
                        (names.isEmpty ? tr("无") : names.joined(separator: " · ")))
                    .foregroundStyle(Color.settingsMuted).lineLimit(1)
            }
        }
        .disabled(agents.isEmpty)
        .padding(.vertical, 16)
    }

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 8) {
            DisclosureGroup(isExpanded: $showingAdvanced) {
                VStack(alignment: .leading, spacing: 0) {
                    settingsRow(tr("显示名称"), symbol: "pencil") {
                        TextField(tr("显示名称"), text: $service.displayName)
                        Text(tr("供应商类型") + " · " + service.providerKind.rawValue)
                            .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    }
                    Color.settingsLine.frame(height: 1)
                    settingsRow(tr("Header 名称"), symbol: "textformat") {
                        TextField(tr("Header 名称"), text: $service.apiKeyHeaderName)
                    }
                    Color.settingsLine.frame(height: 1)
                    settingsRow(tr("Header 前缀"), symbol: "textformat") {
                        TextField(tr("Header 前缀"), text: $service.apiKeyPrefix)
                    }
                    Color.settingsLine.frame(height: 1)
                    HStack(spacing: 24) {
                        Toggle("Structured Output", isOn: $service.supportsStructuredOutput)
                        Toggle(tr("流式输出"), isOn: $service.streamResponses)
                    }
                    .padding(.vertical, 10)
                    Color.settingsLine.frame(height: 1)
                    settingsRow(tr("Endpoint 预览"), symbol: "link") {
                        Text(service.endpointURLString.isEmpty ? tr("未填写") : service.endpointURLString)
                            .textSelection(.enabled)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Color.settingsLine.frame(height: 1)
                    parameterTemplates
                }
            } label: {
                HStack {
                    optionLabel(tr("高级设置"), symbol: "slider.horizontal.3")
                    Spacer()
                    Text(tr("请求头与参数")).foregroundStyle(Color.settingsMuted)
                }
            }
            if let issue = service.authorizationHeaderIssue {
                SettingsRequestWarning(message: issue)
            }
            if let issue = service.parameterIssue(for: nil) {
                SettingsRequestWarning(message: tr("默认参数冲突。\(issue)"))
            }
        }
        .padding(.vertical, 16)
    }

    private var parameterTemplates: some View {
        VStack(alignment: .leading, spacing: 10) {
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
            if service.modelParameters.isEmpty {
                Text(tr("当前供应商尚未配置任何模型参数模板。请求时只会发送基础字段；你可以在这里新增 temperature、max_tokens 或其他自定义参数。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(service.modelParameters) { parameter in
                    ServiceModelParameterDefinitionRow(parameter: $service.modelParameters.element(parameter)) {
                        service.modelParameters.removeAll { $0.id == parameter.id }
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }
}

private struct ServiceModelParameterDefinitionRow: View {
    @Binding var parameter: AIModelParameterDefinition
    let onDelete: () -> Void

    var body: some View {
        SettingsRuleCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    TextField(tr("显示名称"), text: $parameter.displayName)
                    TextField(tr("参数 key"), text: $parameter.key)
                    Button(role: .destructive, action: onDelete) {
                        Label(tr("删除"), systemImage: "trash")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help(tr("删除"))
                }
                .textFieldStyle(.roundedBorder)

                HStack(spacing: 12) {
                    Picker(tr("类型"), selection: $parameter.valueType) {
                        ForEach(AIModelParameterValueType.allCases) { valueType in
                            Text(valueType.displayName).tag(valueType)
                        }
                    }
                    .frame(maxWidth: 175)
                    Spacer(minLength: 0)
                    Toggle(tr("默认启用"), isOn: $parameter.defaultEnabled)
                        .toggleStyle(.checkbox)
                }

                LabeledContent(tr("默认值")) {
                    parameterValueEditor
                        .labelsHidden()
                }

                if let warning = parameter.requestPath.warning {
                    Text(warning)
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
