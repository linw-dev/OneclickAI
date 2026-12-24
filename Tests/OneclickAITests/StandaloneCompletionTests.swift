import Foundation
import Testing
@testable import OneclickAI

@MainActor
@Test(arguments: [true, false], [
    #"{"object":"chat.completion.chunk","choices":[{"index":0,"text":"unfinished","finish_reason":null}]}"#,
    #"{"choices":[{"delta":{"content":"unfinished"}}]}"#,
])
func loneJSONChunkDoesNotBecomeACompletedReply(stream: Bool, incomplete: String) async throws {
    let complete = #"{"choices":[{"message":{"content":"complete"}}]}"#
    let mock = MockTransport([.init(200, incomplete), .init(200, complete)])
    let provider = mock.provider(stream: stream)
    let query = ProviderQuery(agent: AIAgent.defaults[0], services: [provider], mode: .replaceSelection,
                              compare: false, maximumConcurrent: 1)
    let request: ProviderQuery.Request = { config, input, agent, preview in
        try await OpenAICompatibleService(config: config, session: mock.session)
            .streamTransform(text: input, agent: agent, onUpdate: preview)
    }
    await #expect(throws: AIServiceError.self) { _ = try await query.run("original", request: request) }
    #expect(mock.calls.count == 1)
    let result = try await query.run("original", request: request)
    #expect(result.primary.applyText == "complete")
}
