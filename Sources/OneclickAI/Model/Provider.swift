import Foundation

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

struct AIServiceConfig: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var providerKind: AIProviderKind
    var displayName: String
    @RequestString var baseURL: String
    @RequestString var apiKey: String
    var credential: CredentialReference?
    @RequestString var model: String
    var isEnabled: Bool
    var priority: Int
    var supportsStructuredOutput: Bool
    var streamResponses: Bool
    @RequestString var apiKeyHeaderName: String
    @RequestString var apiKeyPrefix: String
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
        modelParameters = try container.decode(.modelParameters, defaultIfMissing: AIModelParameterDefinition.defaultTemplates())
        guard Set(modelParameters.map(\.id)).count == modelParameters.count else {
            throw DecodingError.dataCorruptedError(forKey: .modelParameters, in: container,
                                                  debugDescription: "Duplicate model parameter ID")
        }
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

    static let completionPaths = ["/chat/completions", "/messages", "/chatcompletion_v2"]

    var endpointURLString: String {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        guard var parts = HTTPTransport.endpointComponents(trimmed) else { return trimmed }
        let path = parts.percentEncodedPath
        if !Self.completionPaths.contains(where: { path.hasSuffix($0) || path.hasSuffix($0 + "/") }) {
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
