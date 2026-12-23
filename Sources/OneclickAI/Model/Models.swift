import AppKit
import ApplicationServices
import Foundation

enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case workbench
    case general
    case services
    case agents
    case workflows
    case applications
    case history

    var id: String { rawValue }
}

enum ShortcutMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case fnKey
    case keyboardShortcut

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fnKey:
            return tr("Fn 单键")
        case .keyboardShortcut:
            return tr("自定义快捷键")
        }
    }
}

enum AppShortcutOption: String, CaseIterable, Codable, Identifiable, Sendable {
    case followGlobal
    case fnKey
    case keyboardShortcut

    var id: String { rawValue }

    var resolvedMode: ShortcutMode? {
        switch self {
        case .followGlobal:
            return nil
        case .fnKey:
            return .fnKey
        case .keyboardShortcut:
            return .keyboardShortcut
        }
    }

    func title(globalDescription: String) -> String {
        switch self {
        case .followGlobal:
            return tr("跟随全局主触发（当前：\(globalDescription)）")
        case .fnKey:
            return ShortcutMode.fnKey.displayName
        case .keyboardShortcut:
            return ShortcutMode.keyboardShortcut.displayName
        }
    }
}

enum AutoSelectionMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case disabled
    case currentLine
    case currentParagraph

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .disabled:
            return tr("不自动选择")
        case .currentLine:
            return tr("当前行")
        case .currentParagraph:
            return tr("当前段落")
        }
    }
}

enum AIResultHandlingMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case replaceSelection
    case appendAfterSelection
    case showFloatingPanel

    var id: String { rawValue }

    var manualActions: (primary: Self, secondary: Self) {
        self == .appendAfterSelection
            ? (.appendAfterSelection, .replaceSelection)
            : (.replaceSelection, .appendAfterSelection)
    }

    var displayName: String {
        switch self {
        case .replaceSelection:
            return tr("回填替换")
        case .appendAfterSelection:
            return tr("增添到原文后")
        case .showFloatingPanel:
            return tr("仅浮窗显示")
        }
    }
}

enum ResultWindowPositionMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case mouseRight
    case inputCursorRight
    case nearMouse
    case screenRight
    case screenCenter
    case rememberLast

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .mouseRight:
            return tr("鼠标右侧")
        case .inputCursorRight:
            return tr("输入光标右侧")
        case .nearMouse:
            return tr("鼠标附近")
        case .screenRight:
            return tr("屏幕右侧")
        case .screenCenter:
            return tr("屏幕中央")
        case .rememberLast:
            return tr("记住上次位置")
        }
    }
}

enum ResultWindowMaxHeightOption: Int, CaseIterable, Codable, Identifiable, Sendable {
    case percent50 = 50
    case percent60 = 60
    case percent70 = 70
    case percent80 = 80
    case percent90 = 90
    case percent100 = 100

    var id: Int { rawValue }

    var displayName: String {
        tr("\(rawValue)% 屏幕高度")
    }

    var ratio: CGFloat {
        CGFloat(rawValue) / 100
    }
}

enum ResultWindowActionLayout: String, CaseIterable, Codable, Identifiable, Sendable {
    case bottomBar
    case leadingRail
    case followMouse

    var id: String { rawValue }

    var usesSideRail: Bool {
        switch self {
        case .bottomBar:
            return false
        case .leadingRail, .followMouse:
            return true
        }
    }

    var displayName: String {
        switch self {
        case .bottomBar:
            return tr("底部横排")
        case .leadingRail:
            return tr("左侧竖排")
        case .followMouse:
            return tr("跟随鼠标")
        }
    }

    var descriptionText: String {
        switch self {
        case .bottomBar:
            return tr("复制 / 回填 / 增添按钮保留在窗口底部，适合常规阅读后操作。")
        case .leadingRail:
            return tr("将操作按钮固定在窗口左侧并竖向排列，鼠标更容易快速命中。")
        case .followMouse:
            return tr("根据鼠标落在结果窗口的左侧或右侧，自动把操作按钮贴到对应边缘。")
        }
    }
}

enum StatusMenuTrendRange: String, CaseIterable, Codable, Identifiable, Sendable {
    case days7
    case days30

    var id: String { rawValue }

    var dayCount: Int {
        switch self {
        case .days7:
            return 7
        case .days30:
            return 30
        }
    }

    var title: String {
        switch self {
        case .days7:
            return tr("过去 7 天")
        case .days30:
            return tr("过去 30 天")
        }
    }

    var shortTitle: String {
        switch self {
        case .days7:
            return tr("7 天")
        case .days30:
            return tr("30 天")
        }
    }

    var axisStride: Int {
        switch self {
        case .days7:
            return 1
        case .days30:
            return 5
        }
    }
}

enum StatusMenuChartStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case line
    case bar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .line:
            return tr("折线")
        case .bar:
            return tr("柱状")
        }
    }
}

enum StatusMenuTrendMetric: String, CaseIterable, Codable, Identifiable, Sendable {
    case invocations
    case autoApplied
    case activeAgents

    var id: String { rawValue }

    var title: String {
        switch self {
        case .invocations:
            return tr("调用")
        case .autoApplied:
            return tr("写回")
        case .activeAgents:
            return "Agent"
        }
    }
}

enum AutoSelectionAppOption: String, CaseIterable, Identifiable, Sendable {
    case followGlobal
    case disabled
    case currentLine
    case currentParagraph

    var id: String { rawValue }

    var resolvedMode: AutoSelectionMode? {
        switch self {
        case .followGlobal:
            return nil
        case .disabled:
            return .disabled
        case .currentLine:
            return .currentLine
        case .currentParagraph:
            return .currentParagraph
        }
    }

    func title(globalMode: AutoSelectionMode) -> String {
        switch self {
        case .followGlobal:
            return tr("跟随全局（当前：\(globalMode.displayName)）")
        case .disabled:
            return AutoSelectionMode.disabled.displayName
        case .currentLine:
            return AutoSelectionMode.currentLine.displayName
        case .currentParagraph:
            return AutoSelectionMode.currentParagraph.displayName
        }
    }
}

enum AIResultHandlingAppOption: String, CaseIterable, Identifiable, Sendable {
    case followGlobal
    case replaceSelection
    case appendAfterSelection
    case showFloatingPanel

    var id: String { rawValue }

    var resolvedMode: AIResultHandlingMode? {
        switch self {
        case .followGlobal:
            return nil
        case .replaceSelection:
            return .replaceSelection
        case .appendAfterSelection:
            return .appendAfterSelection
        case .showFloatingPanel:
            return .showFloatingPanel
        }
    }

    func title(globalMode: AIResultHandlingMode) -> String {
        switch self {
        case .followGlobal:
            return tr("跟随全局（当前：\(globalMode.displayName)）")
        case .replaceSelection:
            return AIResultHandlingMode.replaceSelection.displayName
        case .appendAfterSelection:
            return AIResultHandlingMode.appendAfterSelection.displayName
        case .showFloatingPanel:
            return AIResultHandlingMode.showFloatingPanel.displayName
        }
    }
}

enum AppearancePreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }
}

enum AIProviderKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case cliProxyAPI = "CLIProxyAPI"
    case openAI = "OpenAI"
    case azureOpenAI = "Azure OpenAI"
    case deepSeek = "DeepSeek"
    case gemini = "Gemini Compatible"
    case claude = "Claude Compatible"
    case grok = "Grok Compatible"
    case groq = "Groq"
    case openRouter = "OpenRouter"
    case together = "Together"
    case fireworks = "Fireworks"
    case perplexity = "Perplexity"
    case mistral = "Mistral"
    case moonshot = "Moonshot"
    case siliconFlow = "SiliconFlow"
    case zhipu = "Zhipu"
    case volcengine = "Volcengine"
    case minimax = "MiniMax"
    case baichuan = "Baichuan"
    case qwen = "DashScope/Qwen"
    case ollama = "Ollama"
    case vllm = "vLLM"

    var id: String { rawValue }

    var defaultBaseURL: String {
        switch self {
        case .cliProxyAPI:
            return CLIProxyService.defaultBaseURL
        case .openAI:
            return "https://api.openai.com/v1/chat/completions"
        case .azureOpenAI:
            return "https://YOUR-RESOURCE.openai.azure.com/openai/deployments/YOUR-DEPLOYMENT/chat/completions?api-version=2024-08-01-preview"
        case .deepSeek:
            return "https://api.deepseek.com/chat/completions"
        case .gemini:
            return "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
        case .claude:
            return "https://api.anthropic.com/v1/messages"
        case .grok:
            return "https://api.x.ai/v1/chat/completions"
        case .groq:
            return "https://api.groq.com/openai/v1/chat/completions"
        case .openRouter:
            return "https://openrouter.ai/api/v1/chat/completions"
        case .together:
            return "https://api.together.xyz/v1/chat/completions"
        case .fireworks:
            return "https://api.fireworks.ai/inference/v1/chat/completions"
        case .perplexity:
            return "https://api.perplexity.ai/chat/completions"
        case .mistral:
            return "https://api.mistral.ai/v1/chat/completions"
        case .moonshot:
            return "https://api.moonshot.cn/v1/chat/completions"
        case .siliconFlow:
            return "https://api.siliconflow.cn/v1/chat/completions"
        case .zhipu:
            return "https://open.bigmodel.cn/api/paas/v4/chat/completions"
        case .volcengine:
            return "https://ark.cn-beijing.volces.com/api/v3/chat/completions"
        case .minimax:
            return "https://api.minimax.chat/v1/text/chatcompletion_v2"
        case .baichuan:
            return "https://api.baichuan-ai.com/v1/chat/completions"
        case .qwen:
            return "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions"
        case .ollama:
            return "http://127.0.0.1:11434/v1/chat/completions"
        case .vllm:
            return "http://127.0.0.1:8000/v1/chat/completions"
        }
    }

    var defaultModel: String {
        switch self {
        case .cliProxyAPI:
            return CLIProxyService.recommendedModel
        case .openAI:
            return "gpt-4.1-mini"
        case .azureOpenAI:
            return "gpt-4.1-mini"
        case .deepSeek:
            return "deepseek-chat"
        case .gemini:
            return "gemini-2.5-flash"
        case .claude:
            return "claude-3-7-sonnet-latest"
        case .grok:
            return "grok-3-mini"
        case .groq:
            return "llama-3.3-70b-versatile"
        case .openRouter:
            return "openai/gpt-4.1-mini"
        case .together:
            return "meta-llama/Llama-3.3-70B-Instruct-Turbo"
        case .fireworks:
            return "accounts/fireworks/models/llama4-scout-instruct-basic"
        case .perplexity:
            return "sonar"
        case .mistral:
            return "mistral-small-latest"
        case .moonshot:
            return "moonshot-v1-8k"
        case .siliconFlow:
            return "Qwen/Qwen2.5-72B-Instruct"
        case .zhipu:
            return "glm-4.5-flash"
        case .volcengine:
            return "doubao-seed-1-6-250615"
        case .minimax:
            return "MiniMax-M1"
        case .baichuan:
            return "Baichuan4-Turbo"
        case .qwen:
            return "qwen-plus"
        case .ollama:
            return "qwen2.5:7b"
        case .vllm:
            return "Qwen/Qwen2.5-7B-Instruct"
        }
    }

    var defaultHeaderName: String {
        self == .azureOpenAI ? "api-key" : "Authorization"
    }

    var defaultHeaderPrefix: String {
        self == .azureOpenAI ? "" : "Bearer "
    }
}

struct AIAgent: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var systemPrompt: String
    var temperatureEnabled: Bool
    var temperature: Double
    var maxTokensEnabled: Bool
    var maxTokens: Int
    var serviceBindings: [AgentServiceBinding]
    var excludedServiceIDs: [UUID]
    var iconText: String
    var iconImagePNGData: Data?
    var usesLegacyServiceBindingSelectionModel: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case systemPrompt
        case temperatureEnabled
        case temperature
        case maxTokensEnabled
        case maxTokens
        case serviceBindings
        case excludedServiceIDs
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
        self.iconText = Self.sanitizedIconText(iconText)
        self.iconImagePNGData = iconImagePNGData
        self.usesLegacyServiceBindingSelectionModel = false
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        systemPrompt = try container.decode(String.self, forKey: .systemPrompt)
        temperatureEnabled = try container.decodeIfPresent(Bool.self, forKey: .temperatureEnabled) ?? true
        temperature = try container.decode(Double.self, forKey: .temperature)
        maxTokensEnabled = try container.decodeIfPresent(Bool.self, forKey: .maxTokensEnabled) ?? true
        maxTokens = try container.decode(Int.self, forKey: .maxTokens)
        serviceBindings = try container.decodeIfPresent([AgentServiceBinding].self, forKey: .serviceBindings) ?? []
        excludedServiceIDs = try container.decodeIfPresent([UUID].self, forKey: .excludedServiceIDs) ?? []
        iconText = Self.sanitizedIconText(try container.decodeIfPresent(String.self, forKey: .iconText) ?? "")
        iconImagePNGData = try container.decodeIfPresent(Data.self, forKey: .iconImagePNGData)
        usesLegacyServiceBindingSelectionModel = !container.contains(.excludedServiceIDs) && !serviceBindings.isEmpty
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(systemPrompt, forKey: .systemPrompt)
        try container.encode(temperatureEnabled, forKey: .temperatureEnabled)
        try container.encode(temperature, forKey: .temperature)
        try container.encode(maxTokensEnabled, forKey: .maxTokensEnabled)
        try container.encode(maxTokens, forKey: .maxTokens)
        try container.encode(serviceBindings, forKey: .serviceBindings)
        try container.encode(excludedServiceIDs, forKey: .excludedServiceIDs)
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
        excludedServiceIDs.isEmpty ? tr("供应商：默认全部已启用") : tr("供应商：已解绑 \(excludedServiceIDs.count) 个")
    }

    func binding(for serviceID: UUID) -> AgentServiceBinding? {
        serviceBindings.first(where: { $0.serviceID == serviceID })
    }

    func isServiceIncluded(_ serviceID: UUID) -> Bool {
        !excludedServiceIDs.contains(serviceID)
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

struct CustomWorkflow: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var endpointURL: String
    var httpMethod: CustomWorkflowHTTPMethod
    var requestBodyMode: CustomWorkflowRequestBodyMode
    var responseBodyMode: CustomWorkflowResponseBodyMode
    var responseTextExtractionMode: CustomWorkflowTextExtractionMode
    var allowsInsecureTLS: Bool
    var customHeaders: [CustomWorkflowHeader]
    var requestBodyTemplate: String
    var responseDisplayPath: String
    var responseApplyPath: String
    var responseErrorPath: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case endpointURL
        case httpMethod
        case requestBodyMode
        case responseBodyMode
        case responseTextExtractionMode
        case allowsInsecureTLS
        case customHeaders
        case requestBodyTemplate
        case responseDisplayPath
        case responseApplyPath
        case responseErrorPath
        case apiKeyHeaderName
        case apiKeyHeaderPrefix
        case apiKey
    }

    init(
        id: UUID = UUID(),
        name: String,
        endpointURL: String = "",
        httpMethod: CustomWorkflowHTTPMethod = .post,
        requestBodyMode: CustomWorkflowRequestBodyMode = .json,
        responseBodyMode: CustomWorkflowResponseBodyMode = .json,
        responseTextExtractionMode: CustomWorkflowTextExtractionMode = .fullText,
        allowsInsecureTLS: Bool = false,
        customHeaders: [CustomWorkflowHeader] = [],
        requestBodyTemplate: String = """
        {
          "text": {{selection.processed.text}}
        }
        """,
        responseDisplayPath: String = "",
        responseApplyPath: String = "",
        responseErrorPath: String = ""
    ) {
        self.id = id
        self.name = name
        self.endpointURL = endpointURL
        self.httpMethod = httpMethod
        self.requestBodyMode = requestBodyMode
        self.responseBodyMode = responseBodyMode
        self.responseTextExtractionMode = responseTextExtractionMode
        self.allowsInsecureTLS = allowsInsecureTLS
        self.customHeaders = customHeaders
        self.requestBodyTemplate = requestBodyTemplate
        self.responseDisplayPath = responseDisplayPath
        self.responseApplyPath = responseApplyPath
        self.responseErrorPath = responseErrorPath
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        endpointURL = try container.decodeIfPresent(String.self, forKey: .endpointURL) ?? ""
        httpMethod = try container.decodeIfPresent(CustomWorkflowHTTPMethod.self, forKey: .httpMethod) ?? .post
        requestBodyMode = try container.decodeIfPresent(CustomWorkflowRequestBodyMode.self, forKey: .requestBodyMode) ?? .json
        responseBodyMode = try container.decodeIfPresent(CustomWorkflowResponseBodyMode.self, forKey: .responseBodyMode) ?? .json
        responseTextExtractionMode = try container.decodeIfPresent(CustomWorkflowTextExtractionMode.self, forKey: .responseTextExtractionMode) ?? .fullText
        allowsInsecureTLS = try container.decodeIfPresent(Bool.self, forKey: .allowsInsecureTLS) ?? false
        customHeaders = try container.decodeIfPresent([CustomWorkflowHeader].self, forKey: .customHeaders) ?? []
        requestBodyTemplate = try container.decodeIfPresent(String.self, forKey: .requestBodyTemplate) ?? """
        {
          "text": {{selection.processed.text}}
        }
        """
        responseDisplayPath = try container.decodeIfPresent(String.self, forKey: .responseDisplayPath) ?? ""
        responseApplyPath = try container.decodeIfPresent(String.self, forKey: .responseApplyPath) ?? ""
        responseErrorPath = try container.decodeIfPresent(String.self, forKey: .responseErrorPath) ?? ""

        if customHeaders.isEmpty {
            let legacyHeaderName = try container.decodeIfPresent(String.self, forKey: .apiKeyHeaderName)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let legacyHeaderPrefix = try container.decodeIfPresent(String.self, forKey: .apiKeyHeaderPrefix) ?? ""
            let legacyAPIKey = try container.decodeIfPresent(String.self, forKey: .apiKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if !legacyHeaderName.isEmpty, !legacyAPIKey.isEmpty {
                customHeaders = [
                    .init(
                        name: legacyHeaderName,
                        value: legacyHeaderPrefix + legacyAPIKey
                    )
                ]
            }
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(endpointURL, forKey: .endpointURL)
        try container.encode(httpMethod, forKey: .httpMethod)
        try container.encode(requestBodyMode, forKey: .requestBodyMode)
        try container.encode(responseBodyMode, forKey: .responseBodyMode)
        try container.encode(responseTextExtractionMode, forKey: .responseTextExtractionMode)
        try container.encode(allowsInsecureTLS, forKey: .allowsInsecureTLS)
        try container.encode(customHeaders, forKey: .customHeaders)
        try container.encode(requestBodyTemplate, forKey: .requestBodyTemplate)
        try container.encode(responseDisplayPath, forKey: .responseDisplayPath)
        try container.encode(responseApplyPath, forKey: .responseApplyPath)
        try container.encode(responseErrorPath, forKey: .responseErrorPath)
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var resolvedName: String {
        trimmedName.isEmpty ? tr("未命名工作流") : trimmedName
    }

    var trimmedEndpointURL: String {
        endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum CustomWorkflowHTTPMethod: String, CaseIterable, Codable, Hashable, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"

    var displayName: String {
        rawValue
    }
}

enum CustomWorkflowRequestBodyMode: String, CaseIterable, Codable, Hashable, Sendable {
    case json
    case rawText
    case formURLEncoded

    var displayName: String {
        switch self {
        case .json:
            return "JSON"
        case .rawText:
            return tr("纯文本")
        case .formURLEncoded:
            return "Form URL Encoded"
        }
    }

    var contentType: String {
        switch self {
        case .json:
            return "application/json"
        case .rawText:
            return "text/plain; charset=utf-8"
        case .formURLEncoded:
            return "application/x-www-form-urlencoded; charset=utf-8"
        }
    }
}

enum CustomWorkflowResponseBodyMode: String, CaseIterable, Codable, Hashable, Sendable {
    case json
    case plainText

    var displayName: String {
        switch self {
        case .json:
            return "JSON"
        case .plainText:
            return tr("纯文本 / HTML")
        }
    }

    var acceptHeader: String {
        switch self {
        case .json:
            return "application/json"
        case .plainText:
            return "*/*"
        }
    }
}

enum CustomWorkflowTextExtractionMode: String, CaseIterable, Codable, Hashable, Sendable {
    case fullText
    case regex
    case cssSelector
    case xpath

    var displayName: String {
        switch self {
        case .fullText:
            return tr("整段文本")
        case .regex:
            return tr("正则表达式")
        case .cssSelector:
            return tr("CSS 选择器")
        case .xpath:
            return "XPath"
        }
    }
}

struct CustomWorkflowHeader: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var value: String
    var credential: CredentialReference?

    private enum CodingKeys: String, CodingKey { case id, name, value, credential }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(id, forKey: .id)
        try fields.encode(name, forKey: .name)
        // Legacy values are read for migration only. Never serialize a secret.
        try fields.encode("", forKey: .value)
        try fields.encodeIfPresent(credential, forKey: .credential)
    }

    init(
        id: UUID = UUID(),
        name: String = "",
        value: String = ""
    ) {
        self.id = id
        self.name = name
        self.value = value
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedValue: String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum ExecutionTriggerTarget: Hashable, Sendable {
    case agent(UUID)
    case workflow(UUID)

    var id: UUID {
        switch self {
        case .agent(let id), .workflow(let id):
            return id
        }
    }
}

struct AppAutoSelectionAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var mode: AutoSelectionMode

    init(applicationName: String, bundleIdentifier: String, mode: AutoSelectionMode) {
        self.id = bundleIdentifier
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.mode = mode
    }
}

struct AppShortcutAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var mode: ShortcutMode

    init(applicationName: String, bundleIdentifier: String, mode: ShortcutMode) {
        self.id = bundleIdentifier
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.mode = mode
    }
}

struct AppDisabledGlobalAgentAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var agentID: UUID

    init(applicationName: String, bundleIdentifier: String, agentID: UUID) {
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.agentID = agentID
        self.id = "\(bundleIdentifier)::\(agentID.uuidString)"
    }
}

struct AppPreferredAgentAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var agentID: UUID

    init(applicationName: String, bundleIdentifier: String, agentID: UUID) {
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.agentID = agentID
        self.id = bundleIdentifier
    }
}

struct AgentShortcutAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var applicationName: String?
    var bundleIdentifier: String?
    var agentID: UUID
    var mode: ShortcutMode

    private enum CodingKeys: String, CodingKey {
        case id
        case applicationName
        case bundleIdentifier
        case agentID
        case mode
    }

    init(
        id: UUID = UUID(),
        applicationName: String? = nil,
        bundleIdentifier: String? = nil,
        agentID: UUID,
        mode: ShortcutMode = .keyboardShortcut
    ) {
        self.id = id
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.agentID = agentID
        self.mode = mode
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        applicationName = try container.decodeIfPresent(String.self, forKey: .applicationName)
        bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        agentID = try container.decode(UUID.self, forKey: .agentID)
        mode = try container.decodeIfPresent(ShortcutMode.self, forKey: .mode) ?? .keyboardShortcut
    }

    var isGlobal: Bool {
        (bundleIdentifier?.isEmpty ?? true)
    }
}

struct WorkflowShortcutAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var applicationName: String?
    var bundleIdentifier: String?
    var workflowID: UUID
    var mode: ShortcutMode

    init(
        id: UUID = UUID(),
        applicationName: String? = nil,
        bundleIdentifier: String? = nil,
        workflowID: UUID,
        mode: ShortcutMode = .keyboardShortcut
    ) {
        self.id = id
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.workflowID = workflowID
        self.mode = mode
    }

    var isGlobal: Bool {
        (bundleIdentifier?.isEmpty ?? true)
    }
}

struct AppDisabledGlobalWorkflowAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var workflowID: UUID

    init(applicationName: String, bundleIdentifier: String, workflowID: UUID) {
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.workflowID = workflowID
        self.id = "\(bundleIdentifier)::\(workflowID.uuidString)"
    }
}

struct AppResultHandlingAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var mode: AIResultHandlingMode

    init(applicationName: String, bundleIdentifier: String, mode: AIResultHandlingMode) {
        self.id = bundleIdentifier
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.mode = mode
    }
}

enum AIModelParameterValueType: String, Codable, CaseIterable, Identifiable, Sendable {
    case double
    case integer
    case string
    case boolean

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .double:
            return tr("小数")
        case .integer:
            return tr("整数")
        case .string:
            return tr("文本")
        case .boolean:
            return tr("布尔")
        }
    }
}

struct AIModelParameterDefinition: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var key: String
    var displayName: String
    var valueType: AIModelParameterValueType
    var defaultEnabled: Bool
    var doubleValue: Double
    var integerValue: Int
    var stringValue: String
    var boolValue: Bool

    init(
        id: UUID = UUID(),
        key: String,
        displayName: String = "",
        valueType: AIModelParameterValueType,
        defaultEnabled: Bool = true,
        doubleValue: Double = 0,
        integerValue: Int = 0,
        stringValue: String = "",
        boolValue: Bool = false
    ) {
        self.id = id
        self.key = Self.sanitizedKey(key)
        self.displayName = Self.sanitizedDisplayName(displayName)
        self.valueType = valueType
        self.defaultEnabled = defaultEnabled
        self.doubleValue = doubleValue
        self.integerValue = integerValue
        self.stringValue = stringValue
        self.boolValue = boolValue
    }

    var effectiveDisplayName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? sanitizedKey : trimmed
    }

    var sanitizedKey: String {
        Self.sanitizedKey(key)
    }

    var payloadValue: Any {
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

    var valueSummary: String {
        switch valueType {
        case .double:
            return doubleValue.formatted(.number.precision(.fractionLength(1)))
        case .integer:
            return "\(integerValue)"
        case .string:
            let trimmed = stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? tr("空") : trimmed
        case .boolean:
            return boolValue ? "true" : "false"
        }
    }

    static func sanitizedKey(_ key: String) -> String {
        key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sanitizedDisplayName(_ displayName: String) -> String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let reservedRequestKeys: Set<String> = [
        "model",
        "messages",
        "stream",
        "response_format",
    ]

    static func defaultTemplates() -> [AIModelParameterDefinition] {
        [
            .init(
                key: "temperature",
                displayName: tr("温度"),
                valueType: .double,
                defaultEnabled: true,
                doubleValue: 0.2
            ),
            .init(
                key: "max_tokens",
                displayName: tr("最大 Token"),
                valueType: .integer,
                defaultEnabled: true,
                integerValue: 1200
            ),
        ]
    }
}

struct AgentServiceParameterOverride: Identifiable, Codable, Hashable, Sendable {
    var id: UUID { parameterID }
    var parameterID: UUID
    var isEnabled: Bool
    var doubleValue: Double
    var integerValue: Int
    var stringValue: String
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

struct AgentServiceBinding: Identifiable, Codable, Hashable, Sendable {
    var id: UUID { serviceID }
    var serviceID: UUID
    var parameterOverrides: [AgentServiceParameterOverride]

    init(serviceID: UUID, parameterOverrides: [AgentServiceParameterOverride] = []) {
        self.serviceID = serviceID
        self.parameterOverrides = parameterOverrides
    }
}

struct AIServiceConfig: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var providerKind: AIProviderKind
    var displayName: String
    var baseURL: String
    var apiKey: String
    var credential: CredentialReference?
    var model: String
    var isEnabled: Bool
    var priority: Int
    var supportsStructuredOutput: Bool
    var streamResponses: Bool
    var apiKeyHeaderName: String
    var apiKeyPrefix: String
    var modelParameters: [AIModelParameterDefinition]

    enum CodingKeys: String, CodingKey {
        case id
        case providerKind
        case displayName
        case baseURL
        case apiKey
        case credential
        case model
        case isEnabled
        case priority
        case supportsStructuredOutput
        case streamResponses
        case apiKeyHeaderName
        case apiKeyPrefix
        case modelParameters
    }

    init(
        id: UUID,
        providerKind: AIProviderKind,
        displayName: String,
        baseURL: String,
        apiKey: String,
        model: String,
        isEnabled: Bool,
        priority: Int,
        supportsStructuredOutput: Bool,
        streamResponses: Bool,
        apiKeyHeaderName: String,
        apiKeyPrefix: String,
        modelParameters: [AIModelParameterDefinition] = AIModelParameterDefinition.defaultTemplates()
    ) {
        self.id = id
        self.providerKind = providerKind
        self.displayName = displayName
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.model = model
        self.isEnabled = isEnabled
        self.priority = priority
        self.supportsStructuredOutput = supportsStructuredOutput
        self.streamResponses = streamResponses
        self.apiKeyHeaderName = apiKeyHeaderName
        self.apiKeyPrefix = apiKeyPrefix
        self.modelParameters = modelParameters
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        providerKind = try container.decode(AIProviderKind.self, forKey: .providerKind)
        displayName = try container.decode(String.self, forKey: .displayName)
        baseURL = try container.decode(String.self, forKey: .baseURL)
        apiKey = try container.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
        credential = try container.decodeIfPresent(CredentialReference.self, forKey: .credential)
        model = try container.decode(String.self, forKey: .model)
        isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        priority = try container.decode(Int.self, forKey: .priority)
        supportsStructuredOutput = try container.decode(Bool.self, forKey: .supportsStructuredOutput)
        streamResponses = try container.decode(Bool.self, forKey: .streamResponses)
        apiKeyHeaderName = try container.decode(String.self, forKey: .apiKeyHeaderName)
        apiKeyPrefix = try container.decode(String.self, forKey: .apiKeyPrefix)
        modelParameters = try container.decodeIfPresent([AIModelParameterDefinition].self, forKey: .modelParameters) ?? AIModelParameterDefinition.defaultTemplates()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(providerKind, forKey: .providerKind)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(baseURL, forKey: .baseURL)
        try container.encode("", forKey: .apiKey)
        try container.encodeIfPresent(credential, forKey: .credential)
        try container.encode(model, forKey: .model)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(priority, forKey: .priority)
        try container.encode(supportsStructuredOutput, forKey: .supportsStructuredOutput)
        try container.encode(streamResponses, forKey: .streamResponses)
        try container.encode(apiKeyHeaderName, forKey: .apiKeyHeaderName)
        try container.encode(apiKeyPrefix, forKey: .apiKeyPrefix)
        try container.encode(modelParameters, forKey: .modelParameters)
    }

    var displayPriority: Int {
        priority + 1
    }

    var endpointURLString: String {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        guard var parts = HTTPTransport.endpointComponents(trimmed) else { return trimmed }
        let path = parts.percentEncodedPath
        if !["/chat/completions", "/messages", "/chatcompletion_v2"].contains(where: { path.hasSuffix($0) || path.hasSuffix($0 + "/") }) {
            parts.percentEncodedPath = path + (path.hasSuffix("/") ? "" : "/") + "chat/completions"
        }
        return parts.string ?? trimmed
    }

    static func preset(kind: AIProviderKind, priority: Int) -> AIServiceConfig {
        .init(
            id: UUID(),
            providerKind: kind,
            displayName: kind.rawValue,
            baseURL: kind.defaultBaseURL,
            apiKey: "",
            model: kind.defaultModel,
            isEnabled: false,
            priority: priority,
            supportsStructuredOutput: kind != .claude,
            streamResponses: kind != .minimax,
            apiKeyHeaderName: kind.defaultHeaderName,
            apiKeyPrefix: kind.defaultHeaderPrefix,
            modelParameters: AIModelParameterDefinition.defaultTemplates()
        )
    }

    static let defaultPresets: [AIServiceConfig] = AIProviderKind.allCases.enumerated().map { index, kind in
        preset(kind: kind, priority: index)
    }
}

struct HistoryRecord: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var createdAt: Date
    var applicationName: String
    var bundleIdentifier: String
    var agentName: String
    var serviceName: String
    var sourceText: String
    var outputText: String
    var detectedLanguage: String
    var autoApplied: Bool
    var notes: String
}

struct FrontmostApplicationInfo: Hashable, Sendable {
    var displayName: String
    var bundleIdentifier: String
    var processIdentifier: pid_t

    var runningApplication: NSRunningApplication? {
        NSRunningApplication(processIdentifier: processIdentifier)
    }
}

struct PreparedSelection: Hashable, Sendable {
    var text: String
    var segments: [String]
    var wasNormalized: Bool
    var shouldIgnore: Bool
    var ignoreReason: String?
}

struct SelectionSnapshot {
    var application: FrontmostApplicationInfo
    var rawText: String
    var fullText: String?
    var processed: PreparedSelection
    var focusedElement: AXUIElement?
    var selectedRange: CFRange?
    var selectionBounds: CGRect?
    var insertionBounds: CGRect?
    var capturedAt: Date
    var autoSelectedMode: AutoSelectionMode?

    var preferredResultWindowAnchorBounds: CGRect? {
        insertionBounds ?? selectionBounds
    }
}

struct AIServiceExecutionResult: Hashable, Sendable {
    var displayText: String
    var applyText: String
    var service: AIServiceConfig
    var rawText: String

    init(
        text: String,
        service: AIServiceConfig,
        rawText: String
    ) {
        self.displayText = text
        self.applyText = text
        self.service = service
        self.rawText = rawText
    }

    init(
        displayText: String,
        applyText: String,
        service: AIServiceConfig,
        rawText: String
    ) {
        self.displayText = displayText
        self.applyText = applyText
        self.service = service
        self.rawText = rawText
    }

    var text: String {
        displayText
    }
}

struct AIServiceParallelResult: Identifiable, Hashable, Sendable {
    var id: UUID { service.id }
    var service: AIServiceConfig
    var text: String?
    var errorMessage: String?
    var isPrimary: Bool

    var isSuccess: Bool {
        text?.isEmpty == false
    }
}

struct AIServiceExecutionBundle: Hashable, Sendable {
    var primary: AIServiceExecutionResult
    var parallelResults: [AIServiceParallelResult] = []
}
