import Foundation
import Testing
@testable import OneclickAI

/// A single compatible provider may interleave several alternatives when n > 1.
@MainActor
private func indexedReply(_ body: String, stream: Bool = true) async throws -> AIServiceExecutionBundle {
    let mock = MockTransport([.init(200, body)])
    var service = mock.provider(stream: stream)
    service.modelParameters.append(.init(key: "n", valueType: .integer, integerValue: 2))
    let query = ProviderQuery(agent: AIAgent.defaults[0], services: [service], mode: .showFloatingPanel,
                              compare: false, maximumConcurrent: 1)
    defer { #expect(mock.calls.first?.json?["n"] as? Int == 2) }
    return try await query.run("original", request: { config, text, agent, preview in
        try await OpenAICompatibleService(config: config, session: mock.session)
            .streamTransform(text: text, agent: agent, onUpdate: preview)
    }, onUpdate: { _, update in
        if case .preview(let text) = update { #expect(!text.contains("other")) }
    })
}

@MainActor
@Test func interleavedChoicesKeepOneReplyForDisplayAndWriteBack() async throws {
    let body = """
    data: {"choices":[{"index":1,"delta":{"content":"other"}}]}

    data: {"choices":[{"index":0,"delta":{"content":"Hello"}}]}

    data: {"choices":[{"index":1,"finish_reason":"stop"}]}

    data: {"choices":[{"index":0,"delta":{"content":"!"},"finish_reason":"stop"}]}

    data: [DONE]
    """
    let bundle = try await indexedReply(body)
    #expect(bundle.primary.displayText == "Hello!")
    #expect(bundle.primary.applyText == "Hello!")
}

@MainActor
@Test func anotherChoicesStopCannotFinishAnInterruptedReply() async throws {
    let body = """
    data: {"choices":[{"index":0,"delta":{"content":"unfinished"}}]}

    data: {"choices":[{"index":1,"finish_reason":"stop"}]}
    """
    await #expect(throws: AIServiceError.self) { _ = try await indexedReply(body) }
}

@MainActor
@Test(arguments: [true, false])
func reorderedChoicesStillSelectIndexZero(stream: Bool) async throws {
    let body = """
    {"choices":[{"index":1,"message":{"content":"other"},"finish_reason":"length"},
                {"index":0,"message":{"content":"selected"},"finish_reason":"stop"}]}
    """
    let bundle = try await indexedReply(body, stream: stream)
    #expect(bundle.primary.applyText == "selected")
}
