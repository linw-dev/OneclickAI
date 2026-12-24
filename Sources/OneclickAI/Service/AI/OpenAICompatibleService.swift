import Foundation

enum AIServiceError: LocalizedError {
    case invalidURL(String)
    case invalidResponse
    case httpError(Int, String)
    case emptyResponse
    case noEnabledService
    case message(String)

    var errorDescription: String? {
        switch self {
        case let .invalidURL(url):
            return tr("无效的 API 地址：\(url)")
        case .invalidResponse:
            return tr("服务响应格式无法识别")
        case let .httpError(status, body):
            return tr("服务返回错误（\(status)）：\(body)")
        case .emptyResponse:
            return tr("服务未返回结果")
        case .noEnabledService:
            return tr("没有已启用的 AI 服务")
        case let .message(message):
            return message
        }
    }
}

final class OpenAICompatibleService: Sendable {
    typealias Preview = @MainActor @Sendable (String) -> Void

    struct RequestIdentity: Hashable {
        let endpoint: URL
        let keyHeader: String
        let authorization: String?
        let credential: CredentialReference?
        let payload: Data
    }

    private struct RequestOptions: Equatable {
        let stream: Bool
        let structuredOutput: Bool
        var apiKey = ""
    }

    private let config: AIServiceConfig
    private let session: URLSession
    private let vault: CredentialVault

    init(config: AIServiceConfig, session: URLSession? = nil, vault: CredentialVault = .shared) {
        self.config = config
        self.session = session ?? HTTPTransport.shared
        self.vault = vault
    }

    func transform(text: String, agent: AIAgent) async throws -> AIServiceExecutionResult {
        try await executeWithCompatibilityFallbacks(
            text: text,
            agent: agent,
            initialOptions: .init(stream: false, structuredOutput: config.supportsStructuredOutput),
            onUpdate: nil
        )
    }

    /// An explicitly requested connectivity probe sends exactly one fixed prompt.
    /// Do not include agent prompts, user parameters, clipboard data or selections.
    func testConnection() async throws {
        var probe = config
        probe.modelParameters = []
        let client = OpenAICompatibleService(config: probe, session: session, vault: vault)
        let agent = AIAgent(id: UUID(), name: "Connection test", systemPrompt: "Reply only with OK.",
                            temperature: 0, maxTokens: 8)
        let options = RequestOptions(stream: probe.streamResponses, structuredOutput: probe.supportsStructuredOutput,
                                     apiKey: try await authorizationKey())
        try Task.checkCancellation()
        do {
            if options.stream {
                _ = try await client.executeStreamRequest(text: "ping", agent: agent, options: options, onUpdate: { _ in })
            } else {
                _ = try await client.executeStandardRequest(text: "ping", agent: agent, options: options)
            }
        } catch let failure as ProviderHTTPFailure {
            throw failure.userFacing
        }
    }

    /// User initiated, single shot, no model, parameters, selection or agent.
    func availableModels() async throws -> [String] {
        let url = try ModelCatalog.endpoint(for: config)
        var request = try await authorizedRequest(url: url, key: authorizationKey())
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await HTTPTransport.readBody(for: request, in: session, limit: ModelCatalog.byteLimit) { http in
            guard !(200..<300).contains(http.statusCode) else { return }
            let hint = switch http.statusCode {
            case 300..<400: tr("出于隐私考虑未跟随重定向，请将 Base URL 改为最终地址。")
            case 401, 403: tr("请确认 API Key 已保存，并检查 Header 和模型权限。")
            case 429: tr("请求过于频繁或额度不足。")
            default: tr("此地址无法查询模型，请手动输入模型 ID。")
            }
            throw AIServiceError.httpError(http.statusCode, hint)
        }
        return try ModelCatalog.identifiers(in: data)
    }

    private func authorizedRequest(url: URL, key: String) throws -> URLRequest {
        var request = URLRequest(url: url)
        if !key.isEmpty {
            let value = config.apiKeyPrefix + key
            try HTTPTransport.validateHeader(name: config.apiKeyHeaderName, value: value)
            request.setValue(value, forHTTPHeaderField: config.apiKeyHeaderName)
        }
        return request
    }

    private func authorizationKey() async throws -> String {
        try Task.checkCancellation()
        guard let reference = config.credential else { return config.apiKey }
        let values = try await vault.values([reference], for: config.endpointURLString, in: .providers)
        guard let key = values[reference.id] else { throw CredentialError.missing }
        return key
    }

    func streamTransform(text: String, agent: AIAgent, onUpdate: @escaping Preview) async throws -> AIServiceExecutionResult {
        guard config.streamResponses else {
            return try await transform(text: text, agent: agent)
        }

        return try await executeWithCompatibilityFallbacks(
            text: text,
            agent: agent,
            initialOptions: .init(stream: true, structuredOutput: config.supportsStructuredOutput),
            onUpdate: onUpdate
        )
    }

    private func executeWithCompatibilityFallbacks(
        text: String,
        agent: AIAgent,
        initialOptions: RequestOptions,
        onUpdate: Preview?
    ) async throws -> AIServiceExecutionResult {
        if let issue = config.parameterIssue(for: agent) { throw AIServiceError.message(issue) }
        let attempts = compatibilityAttempts(for: initialOptions)
        let apiKey = try await authorizationKey()
        var index = 0
        var retries = 0
        while true {
            try Task.checkCancellation()
            var options = attempts[index]
            options.apiKey = apiKey
            do {
                if options.stream {
                    return try await executeStreamRequest(
                        text: text, agent: agent, options: options, onUpdate: onUpdate ?? { _ in }
                    )
                }
                return try await executeStandardRequest(text: text, agent: agent, options: options)
            } catch let failure as ProviderHTTPFailure {
                try Task.checkCancellation()
                if failure.status == 400 && index + 1 < attempts.count {
                    index += 1
                } else if let delay = failure.delay(forRetry: retries) {
                    retries += 1
                    try await Task.sleep(for: delay)
                } else {
                    throw failure.userFacing
                }
            }
        }
    }

    private func compatibilityAttempts(for initialOptions: RequestOptions) -> [RequestOptions] {
        var attempts = [initialOptions]

        if initialOptions.structuredOutput {
            attempts.append(.init(stream: initialOptions.stream, structuredOutput: false))
        }

        if initialOptions.stream {
            attempts.append(.init(stream: false, structuredOutput: initialOptions.structuredOutput))
            if initialOptions.structuredOutput {
                attempts.append(.init(stream: false, structuredOutput: false))
            }
        }

        return attempts.reduce(into: []) { partialResult, option in
            if !partialResult.contains(option) {
                partialResult.append(option)
            }
        }
    }

    private func executeStandardRequest(text: String, agent: AIAgent, options: RequestOptions) async throws -> AIServiceExecutionResult {
        let request = try makeRequest(text: text, agent: agent, options: options)
        let data = try await HTTPTransport.readBody(for: request, in: session, validate: ProviderHTTPFailure.validate)
        try Task.checkCancellation()
        let content = try CompletionDecoder.content(in: data) ?? ""
        let result = try CompletionDecoder.finalize(content, structured: options.structuredOutput)
        try Task.checkCancellation()
        return .init(text: result.text, service: config, rawText: result.raw)
    }

    private func executeStreamRequest(
        text: String,
        agent: AIAgent,
        options: RequestOptions,
        onUpdate: @escaping Preview
    ) async throws -> AIServiceExecutionResult {
        let request = try makeRequest(text: text, agent: agent, options: options)
        try Task.checkCancellation()
        let (bytes, response) = try await session.bytes(for: request)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw AIServiceError.invalidResponse }
        try ProviderHTTPFailure.validate(http)

        var lines = StreamLines()
        guard http.expectedContentLength <= Int64(lines.maximumBody) else { throw HTTPTransport.responseTooLarge }
        var stream = CompletionEvents(structured: options.structuredOutput, maximumEvent: lines.maximumLine)
        reading: for try await byte in bytes {
            guard let line = try lines.receive(byte) else { continue }
            try Task.checkCancellation()
            switch try stream.receive(line) {
            case .skip: break
            case .preview(let text):
                try await MainActor.run {
                    try Task.checkCancellation()
                    onUpdate(text)
                }
            case .done: break reading
            }
        }
        try Task.checkCancellation()
        if let last = try lines.flush() { _ = try stream.receive(last) }
        let result = try stream.finish()
        try Task.checkCancellation()
        return .init(text: result.text, service: config, rawText: result.raw)
    }

    // Compare actual, agent-specific parameters, including overrides. Never log this value.
    func requestIdentity(for agent: AIAgent) throws -> RequestIdentity {
        let options = RequestOptions(stream: config.streamResponses, structuredOutput: config.supportsStructuredOutput)
        let request = try makeRequest(text: "", agent: agent, options: options)
        guard let endpoint = request.url, let payload = request.httpBody else { throw AIServiceError.invalidResponse }
        return RequestIdentity(
            endpoint: endpoint,
            keyHeader: config.apiKey.isEmpty && config.credential == nil ? "" : config.apiKeyHeaderName.lowercased(),
            authorization: config.apiKey.isEmpty && config.credential == nil ? nil : config.apiKeyPrefix + config.apiKey,
            credential: config.credential,
            payload: payload
        )
    }

    private func makeRequest(text: String, agent: AIAgent, options: RequestOptions) throws -> URLRequest {
        let url = try HTTPTransport.endpoint(config.endpointURLString)
        guard !config.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIServiceError.message(tr("请先在供应商设置中填写模型名称。"))
        }

        var request = try authorizedRequest(url: url, key: options.apiKey)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(options.stream ? "text/event-stream, application/json" : "application/json", forHTTPHeaderField: "Accept")

        let messages: [[String: String]] = [
            ["role": "system", "content": agent.systemPrompt],
            ["role": "user", "content": text],
        ]

        var body = try config.requestParameters(for: agent)
        body["model"] = config.model
        body["messages"] = messages
        body["stream"] = options.stream

        if options.structuredOutput {
            body["response_format"] = [
                "type": "json_schema",
                "json_schema": [
                    "name": "oneclickai_agent_output",
                    "strict": true,
                    "schema": [
                        "type": "object",
                        "additionalProperties": false,
                        "properties": [
                            "transformed_text": ["type": "string"],
                        ],
                        "required": ["transformed_text"],
                    ],
                ],
            ]
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }
}

extension AIServiceConfig {
    func parameterIssue(for agent: AIAgent) -> String? {
        // Avoid building a parameter dictionary on every workbench keystroke
        // when equivalent Unicode spellings are impossible.
        guard modelParameters.count > 1,
              modelParameters.contains(where: { $0.key.utf8.contains(where: { $0 >= 128 }) }) else { return nil }
        do { _ = try requestParameters(for: agent) }
        catch { return error.localizedDescription }
        return nil
    }

    fileprivate func requestParameters(for agent: AIAgent) throws -> [String: Any] {
        var parameters = [String: Any]()
        for parameter in resolvedModelParameters(for: agent) {
            let path = parameter.key.split(separator: ".")
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            try setRequestValue(parameter.value, path: path[...], in: &parameters)
        }
        return parameters
    }

    private func setRequestValue(_ value: Any, path: ArraySlice<String>, in body: inout [String: Any]) throws {
        guard let key = path.first else { return }
        // Swift dictionaries otherwise keep the first spelling with the last
        // value. Exact duplicates still use the last enabled definition.
        if let index = body.index(forKey: key), !body[index].key.utf8.elementsEqual(key.utf8) {
            throw AIServiceError.message(tr("模型参数名的 Unicode 写法冲突。请在供应商设置中重命名或停用其中一个参数。"))
        }
        guard path.count > 1 else {
            body[key] = value
            return
        }
        var nested = body[key] as? [String: Any] ?? [:]
        try setRequestValue(value, path: path.dropFirst(), in: &nested)
        body[key] = nested
    }

    private func resolvedModelParameters(for agent: AIAgent) -> [(key: String, value: Any)] {
        let binding = agent.binding(for: id)
        let overridesByID = Dictionary((binding?.parameterOverrides ?? []).map { ($0.parameterID, $0) }, uniquingKeysWith: { _, last in last })

        return modelParameters.compactMap { definition in
            let key = definition.sanitizedKey
            guard !key.isEmpty else { return nil }
            let path = key.split(separator: ".")
            guard let first = path.first, path.count <= 12,
                  !AIModelParameterDefinition.reservedRequestKeys.contains(first.trimmingCharacters(in: .whitespaces).lowercased()) else { return nil }

            if let override = overridesByID[definition.id] {
                guard override.isEnabled else { return nil }
                return (key, override.payloadValue(for: definition.valueType))
            }

            if let legacyValue = legacyParameterFallback(for: definition, agent: agent) {
                return (key, legacyValue)
            }

            guard definition.defaultEnabled else { return nil }
            return (key, definition.payloadValue)
        }
    }

    private func legacyParameterFallback(for definition: AIModelParameterDefinition, agent: AIAgent) -> Any? {
        switch definition.sanitizedKey.lowercased() {
        case "temperature":
            return agent.temperatureEnabled ? agent.temperature : nil
        case "max_tokens":
            return agent.maxTokensEnabled ? agent.maxTokens : nil
        default:
            return nil
        }
    }
}
