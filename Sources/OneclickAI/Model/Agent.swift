import Foundation

struct AIAgent: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var outputMode: AIResultHandlingMode?
    var name: String
    var dockAction: ResultDockAction = .copy
    @RequestString var systemPrompt: String
    var temperatureEnabled: Bool
    var temperature: Double
    var maxTokensEnabled: Bool
    var maxTokens: Int
    var serviceBindings: [AgentServiceBinding]
    var excludedServiceIDs: [UUID]
    /// Nil preserves the existing opt-out policy. An empty list explicitly
    /// permits no provider, including ones created after the last edit.
    private(set) var allowedServiceIDs: [UUID]?
    var iconText: String
    var iconImagePNGData: Data?
    var usesLegacyServiceBindingSelectionModel: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case outputMode
        case name
        case dockAction
        case systemPrompt
        case temperatureEnabled
        case temperature
        case maxTokensEnabled
        case maxTokens
        case serviceBindings
        case excludedServiceIDs
        case allowedServiceIDs
        case iconText
        case iconImagePNGData
    }

    init(
        id: UUID,
        name: String,
        systemPrompt: String,
        temperatureEnabled: Bool = true,
        temperature: Double,
        maxTokensEnabled: Bool = true,
        maxTokens: Int,
        serviceBindings: [AgentServiceBinding] = [],
        excludedServiceIDs: [UUID] = [],
        iconText: String = "",
        iconImagePNGData: Data? = nil
    ) {
        self.id = id
        self.name = name
        self.systemPrompt = systemPrompt
        self.temperatureEnabled = temperatureEnabled
        self.temperature = temperature
        self.maxTokensEnabled = maxTokensEnabled
        self.maxTokens = maxTokens
        self.serviceBindings = serviceBindings
        self.excludedServiceIDs = excludedServiceIDs
        self.allowedServiceIDs = nil
        self.iconText = Self.sanitizedIconText(iconText)
        self.iconImagePNGData = iconImagePNGData
        self.usesLegacyServiceBindingSelectionModel = false
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // A missing preference inherits the application rule. Invalid data must never enable a write.
        outputMode = container.contains(.outputMode) ? try container.decode(AIResultHandlingMode.self, forKey: .outputMode) : nil
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        dockAction = try container.decodeIfPresent(ResultDockAction.self, forKey: .dockAction) ?? .copy
        systemPrompt = try container.decode(String.self, forKey: .systemPrompt)
        temperatureEnabled = try container.decode(.temperatureEnabled, defaultIfMissing: true)
        temperature = try container.decode(Double.self, forKey: .temperature)
        maxTokensEnabled = try container.decode(.maxTokensEnabled, defaultIfMissing: true)
        maxTokens = try container.decode(Int.self, forKey: .maxTokens)
        serviceBindings = try container.decode(.serviceBindings, defaultIfMissing: [])
        for binding in serviceBindings {
            let overrides = binding.parameterOverrides
            guard Set(overrides.map(\.parameterID)).count == overrides.count else {
                throw DecodingError.dataCorruptedError(forKey: .serviceBindings, in: container,
                                                      debugDescription: "Duplicate parameter override ID")
            }
        }
        excludedServiceIDs = try container.decode(.excludedServiceIDs, defaultIfMissing: [])
        iconText = Self.sanitizedIconText(try container.decodeIfPresent(String.self, forKey: .iconText) ?? "")
        iconImagePNGData = try container.decodeIfPresent(Data.self, forKey: .iconImagePNGData)
        // Replacing a damaged list with [] blocked requests but erased the
        // original restriction on the next edit to any agent. Reject the
        // archive instead. Only an absent key denotes the legacy policy.
        allowedServiceIDs = container.contains(.allowedServiceIDs)
            ? try container.decode([UUID].self, forKey: .allowedServiceIDs) : nil
        usesLegacyServiceBindingSelectionModel = !container.contains(.excludedServiceIDs) &&
            allowedServiceIDs == nil && !serviceBindings.isEmpty
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(outputMode, forKey: .outputMode)
        try container.encode(name, forKey: .name)
        if dockAction != .copy { try container.encode(dockAction, forKey: .dockAction) }
        try container.encode(systemPrompt, forKey: .systemPrompt)
        try container.encode(temperatureEnabled, forKey: .temperatureEnabled)
        try container.encode(temperature, forKey: .temperature)
        try container.encode(maxTokensEnabled, forKey: .maxTokensEnabled)
        try container.encode(maxTokens, forKey: .maxTokens)
        try container.encode(serviceBindings, forKey: .serviceBindings)
        try container.encode(excludedServiceIDs, forKey: .excludedServiceIDs)
        try container.encodeIfPresent(allowedServiceIDs, forKey: .allowedServiceIDs)
        try container.encode(Self.sanitizedIconText(iconText), forKey: .iconText)
        try container.encodeIfPresent(iconImagePNGData, forKey: .iconImagePNGData)
    }

    var modelParametersSummary: String {
        var items: [String] = []
        if temperatureEnabled {
            items.append("temperature: \(temperature.formatted(.number.precision(.fractionLength(1))))")
        }
        if maxTokensEnabled {
            items.append("maxTokens: \(maxTokens)")
        }
        return items.isEmpty ? tr("模型参数：已关闭") : items.joined(separator: " · ")
    }

    var serviceBindingSummary: String {
        if allowedServiceIDs != nil { return tr("仅限手动选中的供应商") }
        return excludedServiceIDs.isEmpty ? tr("供应商：默认全部已启用") : tr("供应商：已解绑 \(excludedServiceIDs.count) 个")
    }

    func binding(for serviceID: UUID) -> AgentServiceBinding? {
        serviceBindings.first(where: { $0.serviceID == serviceID })
    }

    func isServiceIncluded(_ serviceID: UUID) -> Bool {
        (allowedServiceIDs?.contains(serviceID) ?? true) && !excludedServiceIDs.contains(serviceID)
    }

    mutating func useOnly(_ selected: [UUID], among known: [UUID]) {
        var seen = Set<UUID>()
        allowedServiceIDs = selected.filter { seen.insert($0).inserted }
        // Keep existing exclusions meaningful for configurations read by v1.1.
        excludedServiceIDs = known.filter { !seen.contains($0) }
    }

    mutating func setIncluded(_ included: Bool, serviceID: UUID) {
        if included {
            excludedServiceIDs.removeAll { $0 == serviceID }
            if allowedServiceIDs?.contains(serviceID) == false { allowedServiceIDs?.append(serviceID) }
        } else {
            if !excludedServiceIDs.contains(serviceID) { excludedServiceIDs.append(serviceID) }
            allowedServiceIDs?.removeAll { $0 == serviceID }
        }
    }

    mutating func includeAllProviders() {
        allowedServiceIDs = nil
        excludedServiceIDs = []
    }

    static let translateID = UUID(uuidString: "E8BBA4D4-7F99-4EC8-A143-CE8B7FD32001")!
    static let polishID = UUID(uuidString: "E8BBA4D4-7F99-4EC8-A143-CE8B7FD32002")!
    static let summaryID = UUID(uuidString: "E8BBA4D4-7F99-4EC8-A143-CE8B7FD32003")!
    static let codeExplainID = UUID(uuidString: "E8BBA4D4-7F99-4EC8-A143-CE8B7FD32004")!

    static let defaults: [AIAgent] = [
        .init(
            id: translateID,
            name: tr("翻译"),
            systemPrompt: tr("你是专业翻译助手。请把用户提供的文本精准翻译成简体中文，只输出最终译文，不要解释。"),
            temperature: 0.2,
            maxTokens: 1200,
            iconText: tr("译")
        ),
        .init(
            id: polishID,
            name: tr("润色"),
            systemPrompt: tr("你是专业写作助手。请在不改变原意的前提下润色用户提供的文本，使其更自然、清晰、流畅，只输出最终结果。"),
            temperature: 0.5,
            maxTokens: 1400,
            iconText: tr("润")
        ),
        .init(
            id: summaryID,
            name: tr("总结"),
            systemPrompt: tr("你是极简总结助手。请用一句话总结用户提供的内容，只输出总结。"),
            temperature: 0.3,
            maxTokens: 600,
            iconText: tr("总")
        ),
        .init(
            id: codeExplainID,
            name: tr("代码解释"),
            systemPrompt: tr("你是资深软件工程师。请用简体中文解释用户提供的代码片段的用途、关键逻辑和注意点，只输出解释内容。"),
            temperature: 0.2,
            maxTokens: 1600,
            iconText: tr("码")
        ),
    ]

    static func suggestedIconText(for id: UUID) -> String? {
        switch id {
        case translateID:
            return tr("译")
        case polishID:
            return tr("润")
        case summaryID:
            return tr("总")
        case codeExplainID:
            return tr("码")
        default:
            return nil
        }
    }

    static func sanitizedIconText(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2))
    }

    var resolvedIconText: String {
        let sanitized = Self.sanitizedIconText(iconText)
        if !sanitized.isEmpty {
            return sanitized
        }
        if let suggested = Self.suggestedIconText(for: id) {
            return suggested
        }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmedName.first else { return "AI" }
        return String(first)
    }

    var hasCustomImageIcon: Bool {
        iconImagePNGData?.isEmpty == false
    }
}

struct AgentServiceBinding: Identifiable, Codable, Hashable, Sendable {
    var id: UUID { serviceID }
    var serviceID: UUID
    var parameterOverrides: [AgentServiceParameterOverride]

    init(serviceID: UUID, parameterOverrides: [AgentServiceParameterOverride] = []) {
        self.serviceID = serviceID
        self.parameterOverrides = parameterOverrides
    }
}

struct AgentServiceParameterOverride: Identifiable, Codable, Hashable, Sendable {
    var id: UUID { parameterID }
    var parameterID: UUID
    var isEnabled: Bool
    var doubleValue: Double
    var integerValue: Int
    @RequestString var stringValue: String
    var boolValue: Bool

    init(
        parameterID: UUID,
        isEnabled: Bool,
        doubleValue: Double = 0,
        integerValue: Int = 0,
        stringValue: String = "",
        boolValue: Bool = false
    ) {
        self.parameterID = parameterID
        self.isEnabled = isEnabled
        self.doubleValue = doubleValue
        self.integerValue = integerValue
        self.stringValue = stringValue
        self.boolValue = boolValue
    }

    func payloadValue(for valueType: AIModelParameterValueType) -> Any {
        switch valueType {
        case .double:
            return doubleValue
        case .integer:
            return integerValue
        case .string:
            return stringValue
        case .boolean:
            return boolValue
        }
    }

    static func fromDefinition(_ definition: AIModelParameterDefinition) -> AgentServiceParameterOverride {
        .init(
            parameterID: definition.id,
            isEnabled: definition.defaultEnabled,
            doubleValue: definition.doubleValue,
            integerValue: definition.integerValue,
            stringValue: definition.stringValue,
            boolValue: definition.boolValue
        )
    }
}
