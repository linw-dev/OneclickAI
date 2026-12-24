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
    try await waitForAppState { !mock.calls.isEmpty }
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

@MainActor
@Test(arguments: ["\r", "\n", "\r\n"])
func streamJoinsJSONAcrossDataFields(separator: String) async throws {
    let response = [
        "\u{feff}event: message", "id: 1", "data:{", #"data:   "choices": ["#, ": heartbeat", "data:",
        #"data: {"delta":{"content":"} \"{ data: 🍵\n"}}"#, "retry: 500", "data: ]}", "",
        try sse("next"), try sse(" 🌱"), "data:[DONE]",
    ].joined(separator: separator)
    let mock = MockTransport([.init(200, response, chunkSize: 1)])
    let client = OpenAICompatibleService(config: mock.provider(), session: mock.session)
    var previews = [String]()
    let result = try await client.streamTransform(text: "example", agent: AIAgent.defaults[0]) { previews.append($0) }
    #expect(previews.first == "} \"{ data: 🍵\n")
    #expect(result.text == "} \"{ data: 🍵\nnext 🌱")
    #expect(mock.calls.count == 1)
}

@Test func streamHandlesMultilineFinalEventAtEOF() async throws {
    let body = #"data: {"choices":[{"delta":{"content":"end"},"# + "\n" + #"data: "finish_reason":"stop"}]}"#
    let mock = MockTransport([.init(200, body)])
    let client = OpenAICompatibleService(config: mock.provider(), session: mock.session)
    let result = try await client.streamTransform(text: "example", agent: AIAgent.defaults[0]) { _ in }
    #expect(result.text == "end")
}

@Test func streamRejectsExplicitSSEErrorAfterAPreview() async throws {
    let body = try sse("partial") + "\n\nevent: error\ndata: {\"message\":\"private-prompt\"}\n\ndata: [DONE]\n"
    let mock = MockTransport([.init(200, body)])
    let client = OpenAICompatibleService(config: mock.provider(), session: mock.session)
    do {
        _ = try await client.streamTransform(text: "private-prompt", agent: AIAgent.defaults[0]) { _ in }
        Issue.record("An explicit error event must prevent writeback")
    } catch let error as AIServiceError {
        #expect(!error.localizedDescription.contains("private-prompt"))
    }
    #expect(mock.calls.count == 1)
}

@Test func streamCapsCombinedEventBytesIncludingEmptyFields() throws {
    let first = #"data: {"content":"🍵","#
    let last = #""index":0}"#
    let limit = first.utf8.count + 3 + last.utf8.count
    var stream = CompletionEvents(structured: false, maximumEvent: limit)
    for line in [first, "data:", "data", "data: " + last] {
        #expect(try stream.receive(line) == .skip)
    }
    #expect(try stream.receive("") == .preview("🍵"))
    #expect(try stream.receive("data: [DONE]") == .done)
    #expect(try stream.finish().text == "🍵")

    var overflow = CompletionEvents(structured: false, maximumEvent: limit - 1)
    for line in [first, "data:", "data"] { _ = try overflow.receive(line) }
    do {
        _ = try overflow.receive("data: " + last)
        Issue.record("Combined event exceeds its byte limit")
    } catch let error as AIServiceError {
        #expect(error.localizedDescription == HTTPTransport.responseTooLarge.localizedDescription)
    }
}

@Test(arguments: [
    ["data: {", "", #"data: "content":"other"}"#, "", "data: [DONE]"],
    ["data: {", "data: [DONE]"],
    [#"data: {"content":"broken"#, #"data: string"}"#, "", "data: [DONE]"],
    ["data: {", "event: error", #"data: "content":"other"}"#, "", "data: [DONE]"],
    [#"data: {"choices":[{"finish_reason":"stop"}]}"#, "", "data: {"],
    [#"{"content":"a replacement document"}"#],
])
func streamRejectsBrokenEventsAfterAPreview(tail: [String]) async throws {
    let body = try sse("partial") + "\n\n" + tail.joined(separator: "\n")
    let mock = MockTransport([.init(200, body, chunkSize: 1)])
    let client = OpenAICompatibleService(config: mock.provider(), session: mock.session)
    await #expect(throws: AIServiceError.self) {
        _ = try await client.streamTransform(text: "example", agent: AIAgent.defaults[0]) { _ in }
    }
    #expect(mock.calls.count == 1)
}

@Test func streamAcceptsPlainJSONAndAdjacentLegacyData() async throws {
    let plain = "\u{feff}{\r\n\r\n  \"content\":\"  fallback 🍵\"\r\n}"
    let legacy = try "data:\n\n" + sse("first") + "\n" + sse("second") + "\ndata:[DONE]"
    let mock = MockTransport([.init(200, plain, chunkSize: 1), .init(200, legacy, chunkSize: 1)])
    let client = OpenAICompatibleService(config: mock.provider(), session: mock.session)
    for expected in ["  fallback 🍵", "firstsecond"] {
        let result = try await client.streamTransform(text: "example", agent: AIAgent.defaults[0]) { _ in }
        #expect(result.text == expected)
    }
    #expect(mock.calls.count == 2)
}

@Test func streamPublishesMultilinePreviewsAtEventBoundaries() throws {
    var stream = CompletionEvents(structured: false, maximumEvent: 1024)
    #expect(try stream.receive(sse("A"), elapsed: .zero) == .preview("A"))
    #expect(try stream.receive("data: {", elapsed: .milliseconds(1)) == .skip)
    #expect(try stream.receive(#"data: "content":"B"}"#, elapsed: .milliseconds(2)) == .skip)
    #expect(try stream.receive("", elapsed: .milliseconds(33)) == .preview("AB"))
    #expect(try stream.receive("data: {") == .skip)
    #expect(try stream.receive(#"data: "content":"C"}"#) == .skip)
    #expect(try stream.receive("data: [DONE]") == .done)
    #expect(try stream.finish().text == "ABC")
}

@MainActor
@Test func streamCancellationDiscardsThePendingEvent() async throws {
    let body = try sse("first") + "\n\ndata: {\n"
    let mock = MockTransport([.init(200, body, holdOpen: true)])
    let client = OpenAICompatibleService(config: mock.provider(), session: mock.session)
    var previews = [String]()
    let pending = Task {
        try await client.streamTransform(text: "example", agent: AIAgent.defaults[0]) { previews.append($0) }
    }
    defer { pending.cancel() }
    try await waitForAppState { !previews.isEmpty }
    pending.cancel()
    do {
        _ = try await pending.value
        Issue.record("Cancellation must not produce a result")
    } catch {
        #expect(error is CancellationError || (error as? URLError)?.code == .cancelled)
    }
    #expect(previews == ["first"])
    #expect(mock.calls.count == 1)
}
