import Foundation
import Testing
@testable import OneclickAI

@Test func catalogUsesOnlyTheConfiguredOriginAndNoPrompt() async throws {
    let mock = MockTransport([.init(200, #"{"data":[{"id":"z:7b"},{"id":"a/b"},{"id":"a/b"}]}"#)])
    let memory = MemoryCredentials()
    let vault = CredentialVault(backend: memory)
    var service = mock.provider()
    let host = try #require(URL(string: mock.endpoint)?.host)
    service.baseURL = "https://\(host):8181/Custom%2FPath/v1/chat/completions/?api-version=1"
    service.apiKeyHeaderName = "api-key"
    service.apiKeyPrefix = "Custom "
    service.model = ""
    let reference = CredentialReference(endpoint: service.baseURL)
    service.credential = reference
    try await vault.update(.providers, saving: [reference: "sample-model-access"])
    let client = OpenAICompatibleService(config: service, session: mock.session, vault: vault)
    #expect(try await client.availableModels() == ["a/b", "z:7b"])
    #expect(mock.calls.count == 1)
    let call = try #require(mock.calls.first)
    #expect(call.request.url?.absoluteString == "https://\(host):8181/Custom%2FPath/v1/models?api-version=1")
    #expect(call.request.httpMethod == "GET" && call.body.isEmpty)
    #expect(call.request.value(forHTTPHeaderField: "api-key") == "Custom sample-model-access")
    #expect(call.request.value(forHTTPHeaderField: "Cookie") == nil)
    #expect(call.request.value(forHTTPHeaderField: "Authorization") == nil)

    let accesses = memory.accessCount
    for destination in ["http://\(host):8181", "https://\(host):8182", "https://other.invalid:8181"] {
        service.baseURL = destination
        let changed = OpenAICompatibleService(config: service, session: mock.session, vault: vault)
        await #expect(throws: CredentialError.self) { _ = try await changed.availableModels() }
    }
    #expect(memory.accessCount == accesses)
    #expect(mock.calls.count == 1)
}

@Test func displayOriginKeepsPortAndHidesPrivatePathsAndQueries() {
    #expect(HTTPTransport.displayOrigin("http://127.0.0.1:11434/v1?name=hidden") == "http://127.0.0.1:11434")
    #expect(HTTPTransport.displayOrigin("https://example.invalid/private/route?key=hidden") == "https://example.invalid")
    #expect(HTTPTransport.displayOrigin("https://user@example.invalid") == nil)
}

@Test func catalogPreservesDeploymentPathAndRejectsInvalidOrigins() throws {
    var config = AIServiceConfig.preset(kind: .ollama, priority: 0)
    for suffix in ["", "/", "/messages", "/chat/completions/", "/chatcompletion_v2"] {
        config.baseURL = "http://[::1]:11434/v1" + suffix
        #expect(try ModelCatalog.endpoint(for: config).absoluteString == "http://[::1]:11434/v1/models")
    }
    for address in ["", "https://user@example.test", "file:///tmp", "https://a.test:0", "https://a.test#x"] {
        config.baseURL = address
        #expect(throws: AIServiceError.self) { try ModelCatalog.endpoint(for: config) }
    }
}

@Test func catalogFiltersUnusableIdentifiersAndRejectsUnexpectedShapes() throws {
    let input = #"{"models":[{"name":"alpha:latest"},{"model":"b"},{"id":42},{"id":""},{"id":"\nbad"},{"id":"bad\u202e"},{"id":"\u0000"},{"id":" x "}]}"#
    #expect(try ModelCatalog.identifiers(in: Data(input.utf8)) == ["alpha:latest", "b"])
    for body in ["{}", "<html>", #"{"data":[]}"#, #"{"data":[{"id":"wrong"}],"error":"denied"}"#] {
        #expect(throws: AIServiceError.self) { try ModelCatalog.identifiers(in: Data(body.utf8)) }
    }
    #expect(throws: AIServiceError.self) { try ModelCatalog.identifiers(in: Data(count: ModelCatalog.byteLimit + 1)) }
}

@Test func openAIChatCatalogKeepsUnknownIDsAndDoesNotFilterGatewayAliases() throws {
    let allowed = ["gpt-5.4-mini", "gpt-audio-1.5", "future-model", "ft:gpt-4.1:custom", "gpt-transcribertest"]
    let excluded = ["gpt-transcribe", "gpt-4o-mini-transcribe-2025-12-15", "gpt-live-transcribe",
                    "gpt-4o-transcribe-diarize", "whisper-1", "gpt-realtime-2.1", "text-embedding-3-small",
                    "gpt-image-1", "dall-e-3", "omni-moderation-latest", "gpt-4o-mini-tts", "sora-2"]
    func catalog(_ names: [String]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["data": names.map { ["id": $0] }])
    }
    let data = try catalog(allowed + excluded)
    #expect(try ModelCatalog.identifiers(in: data, openAIChatOnly: true) == allowed.sorted())
    #expect(try ModelCatalog.identifiers(in: data) == (allowed + excluded).sorted())
    #expect(throws: AIServiceError.self) {
        try ModelCatalog.identifiers(in: catalog(excluded), openAIChatOnly: true)
    }
}

@Test func openAIModelRestrictionsFollowTheDestinationAndAllowCatalogRecovery() throws {
    var service = AIServiceConfig.preset(kind: .ollama, priority: 0)
    service.model = " gpt-transcribe\n"
    for address in ["https://api.openai.com/v1", "https://API.OPENAI.COM/v1/",
                    "https://eu.api.openai.com/v1/chat/completions/"] {
        service.baseURL = address
        let issue = try #require(service.openAIModelIssue)
        #expect(issue.contains("gpt-5.4-mini") && service.setupIssue == issue)
        let url = try ModelCatalog.endpoint(for: service)
        #expect(url.path == "/v1/models" && OpenAIChat.isOfficial(url))
    }
    service.providerKind = .openAI
    for address in ["https://api.openai.com.example.invalid/v1", "https://gateway.invalid/v1",
                    "http://127.0.0.1:11434/v1"] {
        service.baseURL = address
        #expect(service.setupIssue == nil)
        #expect(try !OpenAIChat.isOfficial(ModelCatalog.endpoint(for: service)))
    }
}

@Test func catalogKeepsExactRepeatsButOmitsIndistinguishableModelIDs() throws {
    let sample = #"{"data":[{"id":"café"},{"id":"cafe\u0301"},{"id":"x"},{"id":"x"},{"id":"a\u0302"}]}"#
    let values = try ModelCatalog.identifiers(in: Data(sample.utf8))
    #expect(values.map { Data($0.utf8) } == ["x", "a\u{302}"].sorted().map { Data($0.utf8) })
    let onlyAmbiguous = #"{"data":[{"id":"cafe\u0301"},{"id":"café"}]}"#
    #expect(throws: AIServiceError.self) { try ModelCatalog.identifiers(in: Data(onlyAmbiguous.utf8)) }
}

@Test(arguments: [301, 401, 404, 429, 503])
func catalogRejectsErrorsWithoutRetryOrEcho(status: Int) async throws {
    let mock = MockTransport([.init(status, "hidden-provider-echo", holdOpen: true)])
    var service = mock.provider()
    service.baseURL += "?parameter=hidden-query"
    let client = OpenAICompatibleService(config: service, session: mock.session)
    do {
        _ = try await client.availableModels()
        Issue.record("Expected a catalog error")
    } catch let error as AIServiceError {
        #expect(!error.localizedDescription.contains("hidden-"))
        #expect(error.localizedDescription.contains(String(status)))
    }
    #expect(mock.calls.count == 1)
}

@Test func cancelCatalogWithoutContactingAnotherEndpoint() async throws {
    let mock = MockTransport([.init(200, "{", holdOpen: true)])
    let client = OpenAICompatibleService(config: mock.provider(), session: mock.session)
    let pending = Task { try await client.availableModels() }
    try await waitForAppState { !mock.calls.isEmpty }
    pending.cancel()
    do {
        _ = try await pending.value
        Issue.record("Unexpected catalog after cancellation")
    } catch {
        #expect(error is CancellationError || (error as? URLError)?.code == .cancelled)
    }
    #expect(mock.calls.count == 1)
}

@Test func responseReaderEnforcesAnnouncedAndActualByteLimits() async throws {
    let mock = MockTransport([
        .init(200, "1234"),
        .init(200, "12345", holdOpen: true),
        .init(200, "", holdOpen: true, headers: ["Content-Length": "50000"]),
    ])
    let request = URLRequest(url: try #require(URL(string: mock.endpoint)))
    let allowed = try await HTTPTransport.readBody(for: request, in: mock.session, limit: 4) { _ in }
    #expect(allowed == Data("1234".utf8))
    for _ in 0..<2 {
        await #expect(throws: AIServiceError.self) {
            _ = try await HTTPTransport.readBody(for: request, in: mock.session, limit: 4) { _ in }
        }
    }
    #expect(mock.calls.count == 3)
}
