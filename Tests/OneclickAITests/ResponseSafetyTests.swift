import Foundation
import Testing
@testable import OneclickAI

@Test func retryDelaysHonorTheServerAndShareABudget() {
    let now = Date(timeIntervalSince1970: 0)
    #expect(ProviderHTTPFailure.parseRetryAfter(" Thu, 01 Jan 1970 00:00:04 GMT ", now: now) == 4)
    #expect(ProviderHTTPFailure.parseRetryAfter("Wed, 31 Dec 1969 23:59:00 GMT", now: now) == 0)
    #expect(ProviderHTTPFailure.parseRetryAfter(" 12 ") == 12)
    #expect(ProviderHTTPFailure.parseRetryAfter("-1") == nil)
    #expect(ProviderHTTPFailure.parseRetryAfter("soon") == nil)
    #expect(ProviderHTTPFailure(status: 503, retryAfter: 3).delay(forRetry: 0) == .seconds(3))
    #expect(ProviderHTTPFailure(status: 429, retryAfter: 0).delay(forRetry: 0) == .milliseconds(350))
    #expect(ProviderHTTPFailure(status: 429, retryAfter: nil).delay(forRetry: 1) == .milliseconds(900))
    #expect(ProviderHTTPFailure(status: 408, retryAfter: nil).delay(forRetry: 2) == nil)
    #expect(ProviderHTTPFailure(status: 429, retryAfter: 30).delay(forRetry: 0) == nil)
    #expect(ProviderHTTPFailure(status: 429, retryAfter: .infinity).delay(forRetry: 0) == nil)
    #expect(ProviderHTTPFailure(status: 404, retryAfter: 1).delay(forRetry: 0) == nil)
}

@Test(arguments: [true, false])
func serverErrorsDoNotEchoInputOrWaitForAnErrorPage(stream: Bool) async throws {
    let mock = MockTransport([
        .init(429, "private-prompt private-api-key", holdOpen: true, headers: ["Retry-After": "60"]),
        .init(400, #"{"error":{"message":"private-prompt private-api-key"}}"#),
        .init(404, "private-URL"),
    ])
    var config = mock.provider(stream: stream)
    config.apiKey = "private-api-key"
    let client = OpenAICompatibleService(config: config, session: mock.session)
    for expected in [429, stream ? 404 : 400] {
        do {
            _ = try await client.streamTransform(text: "private-prompt", agent: AIAgent.defaults[0]) { _ in }
            Issue.record("HTTP errors must not produce output")
        } catch let error as AIServiceError {
            let message = error.localizedDescription
            #expect(!message.contains("private-"))
            #expect(message.contains(String(expected)))
            if expected == 429 { #expect(message.contains("60")) }
        }
    }
    #expect(mock.calls.count == (stream ? 3 : 2))
}

@Test func emptyCompletionDoesNotResubmitThePrompt() async throws {
    let mock = MockTransport([.init(200, #"{"choices":[{"message":{"content":""}}]}"#)])
    let client = OpenAICompatibleService(config: mock.provider(stream: false), session: mock.session)
    await #expect(throws: AIServiceError.self) {
        _ = try await client.transform(text: "sample", agent: AIAgent.defaults[0])
    }
    #expect(mock.calls.count == 1)
}

@Test func transientBudgetIsSharedByCompatibilityAttempts() async throws {
    let mock = MockTransport([.init(503, ""), .init(400, ""), .init(503, ""), .init(400, ""), .init(503, "")])
    let client = OpenAICompatibleService(config: mock.provider(schema: true), session: mock.session)
    await #expect(throws: AIServiceError.self) {
        _ = try await client.streamTransform(text: "sample", agent: AIAgent.defaults[0]) { _ in }
    }
    #expect(mock.calls.count == 5)
}

@Test func cancellationDuringBackoffNeverQueuesANewRequest() async throws {
    let mock = MockTransport([.init(503, "", headers: ["Retry-After": "4"])])
    let client = OpenAICompatibleService(config: mock.provider(stream: false), session: mock.session)
    let pending = Task { try await client.transform(text: "sample", agent: AIAgent.defaults[0]) }
    let deadline = ContinuousClock.now + .seconds(2)
    while mock.calls.isEmpty && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
    try await Task.sleep(for: .milliseconds(35))
    pending.cancel()
    await #expect(throws: CancellationError.self) { try await pending.value }
    #expect(mock.calls.count == 1)
}

@Test func streamLinesRejectUnboundedOrInvalidData() throws {
    var lines = StreamLines(maximumLine: 3, maximumBody: 10)
    for byte in "abc".utf8 { #expect(try lines.receive(byte) == nil) }
    #expect(throws: AIServiceError.self) { try lines.receive(42) }
    var tooMany = StreamLines(maximumLine: 4, maximumBody: 5)
    for byte in "a\nb\nc".utf8 { _ = try tooMany.receive(byte) }
    #expect(throws: AIServiceError.self) { try tooMany.receive(10) }
    var invalid = StreamLines()
    _ = try invalid.receive(0xf0)
    #expect(throws: AIServiceError.self) { try invalid.flush() }
}

@Test(arguments: ["\r", "\n", "\r\n"])
func streamHandlesSSESeparatorsAndAnUnterminatedLastEvent(separator: String) async throws {
    let content = "Alpha\u{2028}Beta\u{0085}\u{2029}🌱"
    let event = try sse(content)
    let body = [":comment", "", event, "", "data: [DONE]"].joined(separator: separator)
    let mock = MockTransport([.init(200, body, chunkSize: 1)])
    let client = OpenAICompatibleService(config: mock.provider(), session: mock.session)
    let result = try await client.streamTransform(text: "sample", agent: AIAgent.defaults[0]) { _ in }
    #expect(result.text == content)
}

@MainActor
@Test func largeResponsesAreRejectedBeforeParsingOrWriteback() async throws {
    let mock = MockTransport(Array(repeating: .init(200, "{}", holdOpen: true,
                                                    headers: ["Content-Length": "50000000"]), count: 3))
    for stream in [true, false] {
        let client = OpenAICompatibleService(config: mock.provider(stream: stream), session: mock.session)
        await #expect(throws: AIServiceError.self) {
            _ = try await client.streamTransform(text: "sample", agent: AIAgent.defaults[0]) { _ in }
        }
    }
    let workflow = CustomWorkflow(name: "Example", endpointURL: mock.endpoint)
    let client = CustomWorkflowService(workflow: workflow, session: mock.session)
    await #expect(throws: AIServiceError.self) {
        _ = try await client.execute(selection: sampleSelection(raw: "sample"))
    }
    #expect(mock.calls.count == 3)
}
