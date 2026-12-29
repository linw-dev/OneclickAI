import Foundation
import Testing
@testable import OneclickAI

private let completion = #"{"choices":[{"message":{"content":"Response 🌱"},"finish_reason":"stop"}]}"#

@Test func connectionTestIsSingleShotAndNeverIncludesCustomParameters() async throws {
    let mock = MockTransport([.init(200, completion), .init(429, "busy")])
    let client = OpenAICompatibleService(config: mock.provider(stream: false), session: mock.session)
    try await client.testConnection()
    await #expect(throws: AIServiceError.self) { try await client.testConnection() }
    #expect(mock.calls.count == 2)
    for call in mock.calls {
        let messages = try #require(call.json?["messages"] as? [[String: String]])
        #expect(messages.compactMap { $0["content"] } == ["Reply only with OK.", "ping"])
        #expect(call.json?["temperature"] == nil)
    }
}

@Test func chatPreflightRejectsOpenAIWebsiteWrongRoutesAndTranscriptionBeforeKeyLookup() async throws {
    let memory = MemoryCredentials()
    let vault = CredentialVault(backend: memory)
    let mock = MockTransport([])
    let agent = AIAgent.defaults[0]
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    service.isEnabled = true
    for address in [
        "https://platform.openai.com/api-keys?key=private", "https://api.openai.com",
        "https://api.openai.com/v1/audio/transcriptions", "https://api.openai.com/v1/v1",
        "http://api.openai.com/v1", "https://YOUR-RESOURCE.openai.azure.com/openai/v1",
        "https://YOUR-WORKSPACE-ID.cn-beijing.maas.aliyuncs.com/compatible-mode/v1",
        "https://api.openai.com/v1",
    ] {
        service.baseURL = address
        service.model = address == "https://api.openai.com/v1" ? "gpt-transcribe" : "gpt-5.4-mini"
        service.credential = CredentialReference(endpoint: service.endpointURLString)
        let issue = try #require(service.setupIssue)
        #expect(!issue.contains("private"))
        let plan = ProviderQuery.Configuration(agent: agent, services: [service], mode: .showFloatingPanel,
                                               compare: false, maximumConcurrent: 1)
        #expect(plan.setupIssue == issue)
        let client = OpenAICompatibleService(config: service, session: mock.session, vault: vault)
        #expect(throws: AIServiceError.self) { try client.requestIdentity(for: agent) }
        await #expect(throws: AIServiceError.self) { try await client.testConnection() }
        await #expect(throws: AIServiceError.self) { _ = try await client.transform(text: "draft", agent: agent) }
        await #expect(throws: AIServiceError.self) {
            _ = try await client.streamTransform(text: "draft", agent: agent) { _ in }
        }
        if service.model != "gpt-transcribe" {
            await #expect(throws: AIServiceError.self) { _ = try await client.availableModels() }
        }
    }
    #expect(memory.accessCount == 0)
}

@Test func openAIChatParametersRespectExplicitLimitsAndReasoningAndLeaveGatewaysAlone() throws {
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    let agent = AIAgent(id: UUID(), name: "Demo", systemPrompt: "Prompt", temperature: 0.3, maxTokens: 277)
    func payload() throws -> [String: Any] {
        let request = try OpenAICompatibleService(config: provider).requestIdentity(for: agent)
        return try #require(JSONSerialization.jsonObject(with: request.payload) as? [String: Any])
    }
    for model in ["gpt-5.4-mini", "gpt-6-luna"] {
        provider.model = model
        let body = try payload()
        #expect(body["max_tokens"] == nil && body["max_completion_tokens"] as? Int == 277)
        #expect(body["temperature"] as? Double == 0.3 && body["reasoning_effort"] as? String == "none")
        #expect((body["messages"] as? [[String: String]])?.first?["role"] == "developer")
    }
    provider.model = "gpt-6.2-sol"
    let reasoningOnly = try payload()
    #expect(reasoningOnly["temperature"] == nil && reasoningOnly["reasoning_effort"] == nil)
    provider.model = "gpt-5.4-mini"
    provider.modelParameters.append(.init(key: "reasoning_effort", valueType: .string, stringValue: "low"))
    provider.modelParameters.append(.init(key: "max_completion_tokens", valueType: .integer, integerValue: 345))
    let explicit = try payload()
    #expect(explicit["temperature"] == nil && explicit["reasoning_effort"] as? String == "low")
    #expect(explicit["max_tokens"] == nil && explicit["max_completion_tokens"] as? Int == 345)
    provider.baseURL = "https://gateway.invalid/v1"
    let gateway = try payload()
    #expect(gateway["temperature"] as? Double == 0.3 && gateway["max_tokens"] as? Int == 277)
    #expect((gateway["messages"] as? [[String: String]])?.first?["role"] == "system")
}

@Test func openAIChat404ExplainsModelAccessWithoutEchoingTheRequest() throws {
    for host in ["api.openai.com", "gateway.invalid"] {
        let url = try #require(URL(string: "https://\(host)/v1/chat/completions?key=private"))
        let response = try #require(HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil))
        do {
            try ProviderHTTPFailure.validate(response)
            Issue.record("Expected a 404")
        } catch let failure as ProviderHTTPFailure {
            let hint = failure.userFacing.localizedDescription
            #expect(hint.contains("404") && !hint.contains("private"))
            #expect(hint.contains("Chat Completions") == (host == "api.openai.com"))
        }
    }
}

@MainActor
@Test func transportReadsSSEAndPublishesCompleteResponse() async throws {
    let body = try sse("  这是一行") + "\r\n\r\n" + sse("\nnext 🌱") + "\r\n\r\ndata: [DONE]\r\n"
    let mock = MockTransport([.init(200, body)])
    let client = OpenAICompatibleService(config: mock.provider(), session: mock.session)
    var snapshots: [String] = []
    let result = try await client.streamTransform(text: "example", agent: AIAgent.defaults[0]) { snapshots.append($0) }
    #expect(result.text == "  这是一行\nnext 🌱")
    #expect(snapshots.first == "  这是一行")
    #expect(mock.calls.count == 1)
    let call = try #require(mock.calls.first)
    #expect(call.request.url?.path == "/v1/chat/completions")
    #expect(call.json?["stream"] as? Bool == true)
    #expect((call.json?["messages"] as? [[String: String]])?.last?["content"] == "example")
}

@MainActor
@Test func clientFallsBackFromSchemaAndStreamOnlyOnBadRequest() async throws {
    let mock = MockTransport([.init(400, "schema"), .init(400, "stream"), .init(400, "schema"), .init(200, completion)])
    let client = OpenAICompatibleService(config: mock.provider(schema: true), session: mock.session)
    let result = try await client.streamTransform(text: "demo", agent: AIAgent.defaults[0]) { _ in }
    #expect(result.text == "Response 🌱")
    #expect(mock.calls.compactMap { $0.json?["stream"] as? Bool } == [true, true, false, false])
    #expect(mock.calls.map { $0.json?["response_format"] != nil } == [true, false, true, false])
}

@MainActor
@Test func nonStreamingCompletionFetchesOnlyItsOwnKey() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let mock = MockTransport([.init(200, completion)])
    var provider = mock.provider(stream: false)
    let reference = CredentialReference(endpoint: provider.baseURL)
    provider.credential = reference
    try await fixture.vault.update(.providers, saving: [reference: "test-credential"])
    let client = OpenAICompatibleService(config: provider, session: mock.session, vault: fixture.vault)
    let result = try await client.transform(text: "demo", agent: AIAgent.defaults[0])
    #expect(result.service.apiKey.isEmpty)
    #expect(result.text == "Response 🌱")
    #expect(mock.calls.first?.request.value(forHTTPHeaderField: "Authorization") == "Bearer test-credential")
    provider.baseURL = "https://other.invalid"
    let moved = OpenAICompatibleService(config: provider, session: mock.session, vault: fixture.vault)
    await #expect(throws: CredentialError.self) { _ = try await moved.transform(text: "demo", agent: AIAgent.defaults[0]) }
    #expect(mock.calls.count == 1)
}

@Test(arguments: [401, 403, 404])
func permanentErrorsRedactKeysWithoutRetry(status: Int) async throws {
    let mock = MockTransport([.init(status, #"{"error":{"message":"auth demo-key-denied"}}"#)])
    var provider = mock.provider(schema: true)
    provider.apiKey = "demo-key-denied"
    let client = OpenAICompatibleService(config: provider, session: mock.session)
    do {
        _ = try await client.streamTransform(text: "demo", agent: AIAgent.defaults[0]) { _ in }
        Issue.record("Expected an HTTP error")
    } catch let error as AIServiceError {
        #expect(!error.localizedDescription.contains("demo-key-denied"))
        #expect(error.localizedDescription.contains(String(status)))
    }
    #expect(mock.calls.count == 1)
}

@Test func transientFailureRetriesAndCancellationStopsTheRequest() async throws {
    let mock = MockTransport([.init(429, "busy"), .init(200, completion), .init(200, "", holdOpen: true)])
    let client = OpenAICompatibleService(config: mock.provider(stream: false), session: mock.session)
    let result = try await client.transform(text: "retry", agent: AIAgent.defaults[0])
    #expect(result.text == "Response 🌱")
    #expect(mock.calls.count == 2)
    let pending = Task { try await client.transform(text: "cancel", agent: AIAgent.defaults[0]) }
    try await waitForAppState { mock.calls.count >= 3 }
    pending.cancel()
    do {
        _ = try await pending.value
        Issue.record("Cancellation must not return a result")
    } catch {
        #expect(error is CancellationError || (error as? URLError)?.code == .cancelled)
    }
    #expect(mock.calls.count == 3)
}

@MainActor
@Test func workbenchCancelsWhenTheSourceChanges() async throws {
    let mock = MockTransport([.init(200, try sse("old") + "\n\n", holdOpen: true)])
    let model = WorkbenchModel()
    model.select(WorkbenchModel.Mode.agent)
    model.run(agent: AIAgent.defaults[0], service: mock.provider(), session: mock.session)
    try await waitForAppState { !model.result.isEmpty }
    #expect(model.result == "old")
    model.edit("new")
    try await Task.sleep(for: .milliseconds(25))
    #expect(model.result.isEmpty && !model.isRunning && model.issue == nil)
    #expect(model.input == "new")
    #expect(mock.calls.count == 1)
}

@MainActor
@Test func workflowMapsDisplayAndWritebackSeparately() async throws {
    let mock = MockTransport([.init(200, #"{"rows":[{"title":"Review","text":"  code\n"}],"error":null}"#)])
    var header = CustomWorkflowHeader(name: "X-Workflow")
    let reference = CredentialReference(endpoint: mock.endpoint)
    let vault = CredentialVault(backend: MemoryCredentials())
    try await vault.update(.workflows, saving: [reference: "sample-value"])
    header.credential = reference
    let workflow = CustomWorkflow(name: "Test", endpointURL: mock.endpoint, customHeaders: [header],
                                  requestBodyTemplate: #"{"value":{{selection.rawText}}}"#,
                                  responseDisplayPath: "rows[0].title", responseApplyPath: "rows[0].text",
                                  responseErrorPath: "error")
    let client = CustomWorkflowService(workflow: workflow, session: mock.session, vault: vault)
    let sample = "First \"quoted\" 行\nnext"
    let result = try await client.execute(selection: sampleSelection(raw: sample, full: "not needed"))
    #expect(result.displayText == "Review")
    #expect(result.applyText == "  code\n")
    #expect(mock.calls.first?.json?["value"] as? String == sample)
    #expect(mock.calls.first?.request.value(forHTTPHeaderField: "X-Workflow") == "sample-value")
}

@MainActor
@Test func workflowRejectsApplicationErrorsEmptyWritesAndBadMappings() async throws {
    let mock = MockTransport([.init(200, #"{"data":["bad"],"error":"failed"}"#),
                              .init(200, #"{"data":[null]}"#), .init(200, #"{"data":["text"]}"#),
                              .init(502, "secret-error-body")])
    for path in ["data[0]", "data[0]", "data[bad]", "data[0]"] {
        let workflow = CustomWorkflow(name: "Test", endpointURL: mock.endpoint,
                                      responseApplyPath: path, responseErrorPath: "error")
        do {
            _ = try await CustomWorkflowService(workflow: workflow, session: mock.session)
                .execute(selection: sampleSelection(raw: "Example"))
            Issue.record("Invalid responses must not be applied")
        } catch let error as AIServiceError {
            #expect(!error.localizedDescription.contains("secret-error-body"))
        }
    }
    #expect(mock.calls.count == 4)
}

@MainActor
@Test func workflowFullTextIgnoresHiddenMappingsAfterModeChange() async throws {
    let response = "First\n  second 🌱"
    let mock = MockTransport([.init(200, response)])
    let workflow = CustomWorkflow(name: "Text", endpointURL: mock.endpoint, responseBodyMode: .plainText,
                                  responseTextExtractionMode: .fullText, responseDisplayPath: "rows[0].title",
                                  responseApplyPath: "rows[0].body", responseErrorPath: "error.message")
    let result = try await CustomWorkflowService(workflow: workflow, session: mock.session)
        .execute(selection: sampleSelection(raw: "example"))
    #expect(result.displayText == response)
    #expect(result.applyText == response)
}

@MainActor
@Test func workflowExtractsTextHTMLAndRegex() async throws {
    let html = #"<html><body><div id="answer"><b class="value">示例 42</b></div></body></html>"#
    let mock = MockTransport(Array(repeating: .init(200, html), count: 3))
    let expressions: [(CustomWorkflowTextExtractionMode, String)] = [
        (.regex, #"<b [^>]*>(.*?)</b>"#), (.cssSelector, "div#answer > b.value"), (.xpath, "//div/b/text()"),
    ]
    for (mode, expression) in expressions {
        let workflow = CustomWorkflow(name: "Test", endpointURL: mock.endpoint, httpMethod: .get, responseBodyMode: .plainText,
                                      responseTextExtractionMode: mode, requestBodyTemplate: "", responseDisplayPath: expression)
        let result = try await CustomWorkflowService(workflow: workflow, session: mock.session)
            .execute(selection: sampleSelection(raw: "test"))
        #expect(result.displayText == "示例 42")
        #expect(result.applyText == result.displayText)
    }
    #expect(mock.calls.allSatisfy { $0.body.isEmpty && $0.request.httpMethod == "GET" })
}
