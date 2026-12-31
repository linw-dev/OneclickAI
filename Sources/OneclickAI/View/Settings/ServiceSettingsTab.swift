import SwiftUI

struct ServiceSettingsTab: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @ViewState private var query = ""
    @ViewState private var cursor: UUID?
    @ViewState private var focusRequest = 0
    @ViewState private var outcomes: [UUID: ProviderConnectionOutcome] = [:]
    @ViewState private var hasCredentialDraft = false
    @ViewState private var confirmReset = false
    @ViewState private var confirmDelete = false
    @ViewState private var confirmDiscard = false
    @ViewState private var findAfterDiscard = false

    var body: some View {
        VStack(spacing: 0) {
            if let service = selectedService {
                detailHeader(service)
                ServiceConfigurationDetailView(
                    service: binding(for: service), outcome: $outcomes[service.id],
                    hasCredentialDraft: $hasCredentialDraft
                )
                .id(service.id)
            } else {
                overview
            }
        }
        .modifier(CredentialStatus(store: serviceRegistry))
        .onChange(of: appState.selectedProviderSettingsID) { _ in hasCredentialDraft = false }
        .onChange(of: serviceRegistry.services.map(\.id)) { ids in
            outcomes = outcomes.filter { ids.contains($0.key) }
            if appState.selectedProviderSettingsID != nil, selectedService == nil {
                appState.selectedProviderSettingsID = nil
            }
        }
        .onDisappear { appState.selectedProviderSettingsID = nil }
        .alert(tr("丢弃尚未保存的 API Key？"), isPresented: $confirmDiscard) {
            Button(tr("丢弃输入"), role: .destructive) { back(find: findAfterDiscard) }
            Button(tr("取消"), role: .cancel) {}
        } message: {
            Text(tr("尚未保存，离开此配置会丢弃输入。"))
        }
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
                Task { if await serviceRegistry.resetToDefaults() { query = ""; cursor = nil } }
            }
            Button(tr("取消"), role: .cancel) {}
        } message: {
            Text(tr("将移除自定义供应商、连接参数和 API Key，并关闭全部供应商。"))
        }
    }

    @ViewBuilder private var overview: some View {
        let list = ProviderSettingsList(serviceRegistry.services, search: query)
        let active = list.highlightedID(cursor)
        SettingsPageHeader(.services) {
            SettingsQueryField(
                placeholder: tr("搜索供应商或模型"),
                changed: { query = $0; cursor = nil },
                move: { cursor = list.highlightedID(active, movingBy: $0) },
                submit: { if let active { open(active) } },
                cancel: { query = ""; cursor = nil },
                value: query, focusRequest: focusRequest
            )
            .frame(width: 240, height: SettingsFieldMetrics.height)
            .overlay(alignment: .trailing) {
                Button("⌘F") { focusRequest += 1 }
                    .buttonStyle(.plain).keyboardShortcut("f", modifiers: .command)
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.settingsMuted)
                    .padding(.trailing, 12).opacity(query.isEmpty ? 1 : 0)
                    .allowsHitTesting(query.isEmpty)
                    .accessibilityLabel(tr("在列表中查找"))
            }
            addMenu
        }
        if serviceRegistry.services.isEmpty {
            SettingsEmptyStateView(title: tr("暂无供应商配置"), systemImage: "network",
                                   message: tr("点「新增供应商」添加预置或自定义接口。"))
        } else if list.services.isEmpty {
            SettingsEmptyStateView(title: tr("没有匹配的供应商"), systemImage: "magnifyingglass",
                                   message: tr("请尝试调整搜索关键词。"))
        } else {
            ProviderOverview(list: list, outcomes: outcomes,
                             highlight: list.isFiltering || cursor != nil ? active : nil, open: open)
        }
    }

    private var addMenu: some View {
        Menu {
            Button(tr("自定义兼容接口")) { addService(.custom) }
            Divider()
            ForEach(AIProviderKind.presets.sorted { $0.rawValue < $1.rawValue }) { kind in
                Button(kind.rawValue) { addService(kind) }
            }
            Divider()
            Button(tr("恢复默认预置"), role: .destructive) { confirmReset = true }
        } label: {
            Label(tr("新增供应商"), systemImage: "plus")
        }
        .menuStyle(.button)
        .fixedSize()
    }

    private func detailHeader(_ service: AIServiceConfig) -> some View {
        HStack(spacing: 12) {
            Button { requestBack() } label: {
                Label(tr("供应商"), systemImage: "chevron.left").labelStyle(.titleAndIcon)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.settingsAccent)
            .keyboardShortcut("[", modifiers: .command)
            .help(tr("返回供应商列表") + " (⌘[)")
            .fixedSize()
            Color.settingsLine.frame(width: 1, height: 20)
            ProviderIcon(kind: service.providerKind, size: 23)
            Text(ProviderSettingsList.name(of: service))
                .font(.system(size: 18, weight: .semibold)).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button { requestBack(find: true) } label: {
                Label(tr("搜索供应商或模型"), systemImage: "magnifyingglass")
            }
            .keyboardShortcut("f", modifiers: .command)
            .help(tr("在列表中查找 (⌘F)"))
            Menu {
                Button(tr("删除当前供应商"), role: .destructive) { confirmDelete = true }
                Divider()
                Button(tr("恢复默认预置"), role: .destructive) { confirmReset = true }
            } label: {
                Label(tr("更多"), systemImage: "ellipsis.circle")
            }
            .menuStyle(.button).menuIndicator(.hidden).fixedSize().help(tr("更多"))
        }
        .labelStyle(.iconOnly)
        .buttonStyle(SettingsActionStyle())
        .padding(.horizontal, 24)
        .frame(height: 64)
        .overlay(alignment: .bottom) { Color.settingsLine.frame(height: 1) }
    }

    private func requestBack(find: Bool = false) {
        if hasCredentialDraft {
            findAfterDiscard = find
            confirmDiscard = true
        } else {
            back(find: find)
        }
    }

    private func back(find: Bool) {
        cursor = find ? nil : appState.selectedProviderSettingsID
        if find { focusRequest += 1 }
        appState.selectedProviderSettingsID = nil
    }

    private func open(_ id: UUID) {
        appState.selectedProviderSettingsID = id
    }

    private var selectedService: AIServiceConfig? {
        guard let id = appState.selectedProviderSettingsID else { return nil }
        return serviceRegistry.services.first { $0.id == id }
    }

    private func binding(for service: AIServiceConfig) -> Binding<AIServiceConfig> {
        Binding(
            get: { serviceRegistry.services.first { $0.id == service.id } ?? service },
            set: { serviceRegistry.update($0) }
        )
    }

    private func addService(_ kind: AIProviderKind) {
        query = ""
        open(serviceRegistry.addService(kind: kind).id)
    }
}

private struct ServiceConfigurationDetailView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @EnvironmentObject private var agentManager: AIAgentManager
    @Binding var service: AIServiceConfig
    @Binding var outcome: ProviderConnectionOutcome?
    @Binding var hasCredentialDraft: Bool

    @ViewState private var showingAgents = false
    @ViewState private var showingAdvanced = false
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
        }
    }

    private var configurationTitle: some View {
        HStack(spacing: 12) {
            Text(tr("基础配置")).font(.system(size: 14, weight: .semibold))
            Spacer()
            if let index = serviceRegistry.enabledServices.firstIndex(where: { $0.id == service.id }) {
                Text(tr("优先级 \(index + 1)"))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Color.settingsMuted)
                    .help(tr("在供应商列表中拖动调整优先级。"))
                Color.settingsLine.frame(width: 1, height: 14)
            }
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
                    if saved {
                        outcome = nil
                        credentialRevision += 1
                    }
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
                let endpointIssue = service.chatEndpointIssue
                TextField("Base URL", text: $service.baseURL)
                    .settingsInput(invalid: endpointIssue != nil)
                if let issue = endpointIssue {
                    SettingsRequestWarning(message: issue)
                } else {
                    EndpointNotice(address: service.baseURL.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            Color.settingsLine.frame(height: 1)
            ProviderConnectionTest(service: service, hasCredentialDraft: hasCredentialDraft, outcome: $outcome)
                .id(credentialRevision)
        }
        .buttonStyle(SettingsActionStyle())
        .padding(.horizontal, 16)
        .settingsSurface()
    }

    private func settingsRow<Content: View>(
        _ title: String, symbol: String, @ViewBuilder content: () -> Content
    ) -> some View {
        SettingsFieldRow(title, symbol: symbol, content: content)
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
                        TextField(tr("显示名称"), text: $service.displayName).settingsInput()
                        Text(tr("供应商类型") + " · " + service.providerKind.rawValue)
                            .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    }
                    Color.settingsLine.frame(height: 1)
                    settingsRow(tr("Header 名称"), symbol: "textformat") {
                        TextField(tr("Header 名称"), text: $service.apiKeyHeaderName).settingsInput()
                    }
                    Color.settingsLine.frame(height: 1)
                    settingsRow(tr("Header 前缀"), symbol: "textformat") {
                        TextField(tr("Header 前缀"), text: $service.apiKeyPrefix).settingsInput()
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
                    TextField(tr("显示名称"), text: $parameter.displayName).settingsInput()
                    TextField(tr("参数 key"), text: $parameter.key).settingsInput()
                    Button(role: .destructive, action: onDelete) {
                        Label(tr("删除"), systemImage: "trash")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help(tr("删除"))
                }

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
                .settingsInput().frame(width: SettingsFieldMetrics.numberWidth)
        case .integer:
            TextField(tr("默认整数值"), value: $parameter.integerValue, format: .number)
                .settingsInput().frame(width: SettingsFieldMetrics.numberWidth)
        case .string:
            TextField(tr("默认文本值"), text: $parameter.stringValue).settingsInput()
        case .boolean:
            Toggle(parameter.boolValue ? "true" : "false", isOn: $parameter.boolValue)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}
