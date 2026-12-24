import SwiftUI

struct AgentServiceBindingsSplitView: View {
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @Binding var agent: AIAgent

    @ViewState private var selectedServiceID: UUID?

    var body: some View {
        GeometryReader { geometry in
            if let issue = serviceRegistry.blockingIssue {
                SettingsEmptyStateView(
                    title: tr("供应商已暂停使用"),
                    systemImage: "exclamationmark.triangle",
                    message: issue.localizedDescription
                )
            } else if sidebarItems.isEmpty {
                SettingsEmptyStateView(
                    title: tr("暂无已启用供应商"),
                    systemImage: "shippingbox",
                    message: tr("当前没有可用的已启用供应商。你可以先去供应商页启用供应商，再回到这里为各供应商配置参数覆盖。")
                )
            } else if geometry.size.width < 560 {
                VStack(alignment: .leading, spacing: 10) {
                    actions
                    Picker(tr("所选供应商"), selection: $selectedServiceID) {
                        ForEach(sidebarItems) { item in
                            Text(item.title + " · " + item.trailingBadgeText).tag(Optional(item.serviceID))
                        }
                    }
                    detail
                }
            } else {
                HSplitView {
                    VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                        actions.padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)
                        List(selection: $selectedServiceID) {
                            ForEach(sidebarItems) { item in
                                sidebarRow(for: item).tag(item.serviceID)
                            }
                        }
                    }
                    .frame(minWidth: 215, idealWidth: 250, maxWidth: 290)
                    detail
                }
            }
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
        .onChange(of: serviceRegistry.needsMigration) { _ in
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

    private var actions: some View {
        HStack(spacing: SettingsSidebarMetrics.controlRowSpacing) {
            Button {
                includeAllServices()
            } label: {
                Label(tr("全部启用"), systemImage: "arrow.counterclockwise")
            }
            .disabled(agent.excludedServiceIDs.isEmpty && agent.allowedServiceIDs == nil)
            .help(tr("允许此 Agent 使用全部已启用及以后启用的供应商"))

            Spacer()

            Text(tr("参与中 \(includedEnabledServicesCount)/\(enabledServices.count)"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var detail: some View {
        Group {
            if let selectedService {
                AgentServiceDetailView(
                    service: selectedService,
                    binding: bindingForService(selectedService),
                    setupIssue: selectedService.setupIssue(for: agent),
                    isIncluded: agent.isServiceIncluded(selectedService.id),
                    isOnlySelection: agent.allowedServiceIDs == [selectedService.id],
                    restricted: agent.allowedServiceIDs != nil,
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

    @ViewBuilder
    private func sidebarRow(for item: AgentServiceSidebarItem) -> some View {
        let isSelected = selectedServiceID == item.serviceID
        SettingsSidebarSelectableContainer(isSelected: isSelected) {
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
        agent.includeAllProviders()
    }

    private func toggleInclusion(for service: AIServiceConfig) {
        let included = !agent.isServiceIncluded(service.id)
        agent.setIncluded(included, serviceID: service.id)
        normalizeExcludedServiceIDs()
    }

    private func keepOnly(_ service: AIServiceConfig) {
        agent.useOnly([service.id], among: serviceRegistry.services.map(\.id))
    }

    private func synchronizeSelectedBinding() {
        if let selectedServiceID,
           sidebarItems.contains(where: { $0.serviceID == selectedServiceID }) {
            return
        }
        selectedServiceID = sidebarItems.first?.serviceID
    }

    private func normalizeServiceBindings() {
        let normalized = serviceRegistry.reconciledBindings(agent.serviceBindings, normalize: normalizeBinding)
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
    let setupIssue: String?
    let isIncluded: Bool
    let isOnlySelection: Bool
    let restricted: Bool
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

                            if isIncluded, let setupIssue {
                                SettingsRequestWarning(message: setupIssue)
                            } else {
                                Text(statusDescription)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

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
        if restricted {
            return isIncluded
                ? tr("此供应商已获选。新增的供应商默认不参与，除非你手动启用它们或选择“全部启用”。")
                : tr("此供应商不会收到内容。选择“重新启用”可把它加入允许列表。")
        }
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
        .disabled(isOnlySelection)
        .help(tr("仅向这个配置发送内容。新增的供应商默认不参与。"))
    }

    private var participationBadge: some View {
        if isIncluded, setupIssue != nil {
            return statusBadge(text: tr("需修正"), tint: .orange)
        }
        return statusBadge(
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
        VStack(alignment: .leading, spacing: 6) {
            fields
            if override.isEnabled, let issue = definition.requestPath.warning {
                SettingsRequestWarning(message: issue)
            }
        }
    }

    private var fields: some View {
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
