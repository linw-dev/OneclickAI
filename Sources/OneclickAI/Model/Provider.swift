import Foundation

enum AIProviderKind: String, CaseIterable, Codable, Identifiable, Sendable {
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
    case cohere = "Cohere"
    case cerebras = "Cerebras"
    case nvidia = "NVIDIA NIM"
    case huggingFace = "Hugging Face"
    case moonshot = "Moonshot"
    case moonshotIntl = "Kimi (International)"
    case siliconFlow = "SiliconFlow"
    case siliconFlowIntl = "SiliconFlow (International)"
    case zhipu = "Zhipu"
    case zai = "Z.ai"
    case volcengine = "Volcengine"
    case minimax = "MiniMax"
    case minimaxIntl = "MiniMax (International)"
    case baichuan = "Baichuan"
    case qwen = "DashScope/Qwen"
    case qwenIntl = "Qwen (Singapore)"
    case qianfan = "Baidu Qianfan"
    case hunyuan = "Tencent Hunyuan"
    case ollama = "Ollama"
    case lmStudio = "LM Studio"
    case vllm = "vLLM"
    case custom = "Custom Compatible API"

    var id: String { rawValue }

    static let presets = allCases.filter { $0 != .custom }

    var searchAliases: String {
        switch self {
        case .gemini: "Google 谷歌"
        case .claude: "Anthropic"
        case .grok: "xAI"
        case .deepSeek: "深度求索"
        case .qwen, .qwenIntl: "阿里云 百炼 通义千问 DashScope Alibaba"
        case .moonshot, .moonshotIntl: "月之暗面 Kimi Moonshot"
        case .siliconFlow, .siliconFlowIntl: "硅基流动"
        case .zhipu, .zai: "智谱 GLM"
        case .volcengine: "火山引擎 方舟 豆包 字节跳动 Doubao"
        case .minimax, .minimaxIntl: "稀宇科技"
        case .baichuan: "百川"
        case .qianfan: "百度千帆 文心一言 ERNIE"
        case .hunyuan: "腾讯混元"
        case .ollama, .lmStudio, .vllm: "本地 local"
        case .custom: "自定义兼容接口"
        default: ""
        }
    }

    var defaultBaseURL: String { defaults.endpoint }
    var defaultModel: String { defaults.model }

    // Used only for new instances. Existing endpoints and credentials are user-owned.
    private var defaults: (endpoint: String, model: String) {
        switch self {
        case .openAI:
            ("https://api.openai.com/v1/chat/completions", "gpt-5.4-mini")
        case .azureOpenAI:
            ("https://YOUR-RESOURCE.openai.azure.com/openai/v1/chat/completions", "gpt-5.4-mini")
        case .deepSeek:
            ("https://api.deepseek.com/chat/completions", "deepseek-flash")
        case .gemini:
            ("https://generativelanguage.googleapis.com/v1beta/openai/chat/completions", "gemini-helium")
        case .claude:
            ("https://api.anthropic.com/v1/chat/completions", "claude-haiku-4-5-20251001")
        case .grok:
            ("https://api.grok.com/v1/chat/completions", "grok-4.7")
        case .groq:
            ("https://api.groq.com/openai/v1/chat/completions", "openai/gpt-oss-20b")
        case .openRouter:
            ("https://openrouter.ai/api/v1/chat/completions", "openai/gpt-oss-20b")
        case .together:
            ("https://api.together.ai/v1/chat/completions", "MiniMaxAI/MiniMax-M3.1-Flash")
        case .fireworks:
            ("https://api.fireworks.ai/inference/v1/chat/completions", "accounts/fireworks/models/glm-5p3-flash")
        case .perplexity:
            ("https://api.perplexity.ai/chat/completions", "sonar")
        case .mistral:
            ("https://api.mistral.ai/v1/chat/completions", "mistral-small-latest")
        case .cohere:
            ("https://api.cohere.ai/compatibility/v1/chat/completions", "command-a-plus-05-2026")
        case .cerebras:
            ("https://api.cerebras.ai/v1/chat/completions", "qwen-3.8-27b")
        case .nvidia:
            ("https://integrate.api.nvidia.com/v1/chat/completions", "meta/llama-3.3-70b-instruct")
        case .huggingFace:
            ("https://router.huggingface.co/v1/chat/completions", "deepseek-ai/DeepSeek-V4.1-Flash-1017")
        case .moonshot:
            ("https://api.moonshot.cn/v1/chat/completions", "kimi-k3.2-flash")
        case .moonshotIntl:
            ("https://api.moonshot.ai/v1/chat/completions", "kimi-k3.2-flash")
        case .siliconFlow:
            ("https://api.siliconflow.cn/v1/chat/completions", "Qwen/Qwen2.5-72B-Instruct")
        case .siliconFlowIntl:
            ("https://api.siliconflow.com/v1/chat/completions", "deepseek-ai/DeepSeek-R1")
        case .zhipu:
            ("https://open.bigmodel.cn/api/paas/v4/chat/completions", "glm-5.3-flash")
        case .zai:
            ("https://api.z.ai/api/paas/v4/chat/completions", "glm-5.4")
        case .volcengine:
            ("https://ark.cn-beijing.volces.com/api/v3/chat/completions", "doubao-seed-1-6-250615")
        case .minimax:
            ("https://api.minimax.cn/v1/chat/completions", "MiniMax-M4")
        case .minimaxIntl:
            ("https://api.minimax.io/v1/chat/completions", "MiniMax-M4")
        case .baichuan:
            ("https://api.baichuan-ai.com/v1/chat/completions", "Baichuan4-Turbo")
        case .qwen:
            ("https://YOUR-WORKSPACE-ID.cn-beijing.maas.aliyuncs.com/compatible-mode/v1/chat/completions", "qwen-plus")
        case .qwenIntl:
            ("https://YOUR-WORKSPACE-ID.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1/chat/completions", "qwen-plus")
        case .qianfan:
            ("https://qianfan.baidubce.com/v2/chat/completions", "ernie-5.1")
        case .hunyuan:
            ("https://api.hunyuan.cloud.tencent.com/v1/chat/completions", "hunyuan-turbos-latest")
        case .ollama:
            ("http://127.0.0.1:11434/v1/chat/completions", "qwen2.5:7b")
        case .lmStudio:
            ("http://127.0.0.1:1234/v1/chat/completions", "")
        case .vllm:
            ("http://127.0.0.1:8000/v1/chat/completions", "Qwen/Qwen2.5-7B-Instruct")
        case .custom:
            ("", "")
        }
    }

    var defaultHeaderName: String {
        self == .azureOpenAI ? "api-key" : "Authorization"
    }

    var defaultHeaderPrefix: String {
        self == .azureOpenAI ? "" : "Bearer "
    }

    var defaultParameters: [AIModelParameterDefinition] {
        var parameters = AIModelParameterDefinition.defaultTemplates()
        // These presets target models with fixed sampling. Removing the field
        // also keeps older Agents' temperature sliders out of their requests.
        switch self {
        case .azureOpenAI, .gemini, .minimax, .minimaxIntl, .moonshot, .moonshotIntl, .together:
            parameters.removeAll { $0.key == "temperature" }
        default:
            break
        }
        // Azure identifies the deployment by its user-defined name, so model
        // family detection cannot select the right token parameter at runtime.
        if self == .azureOpenAI, let index = parameters.firstIndex(where: { $0.key == "max_tokens" }) {
            parameters[index].key = "max_completion_tokens"
        }
        return parameters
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
        let kind = try container.decode(String.self, forKey: .providerKind)
        displayName = try container.decode(String.self, forKey: .displayName)
        if kind == "CLIProxyAPI" {
            // Preserve the instance, its endpoint-bound key and Agent references.
            providerKind = .custom
            if displayName == kind { displayName = AIProviderKind.custom.rawValue }
        } else if let known = AIProviderKind(rawValue: kind) {
            providerKind = known
        } else {
            throw DecodingError.dataCorruptedError(forKey: .providerKind, in: container,
                                                  debugDescription: "Unknown provider kind")
        }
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
            supportsStructuredOutput: kind == .openAI,
            streamResponses: true,
            apiKeyHeaderName: kind.defaultHeaderName,
            apiKeyPrefix: kind.defaultHeaderPrefix,
            modelParameters: kind.defaultParameters
        )
    }

    static var defaultPresets: [AIServiceConfig] {
        AIProviderKind.presets.enumerated().map { index, kind in
            preset(kind: kind, priority: index)
        }
    }
}
