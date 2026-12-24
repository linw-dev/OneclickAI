import Foundation
import Testing
@testable import OneclickAI

@Test(arguments: [1, 8])
func responseBodiesStaySeparateOnSharedSessions(queueWidth: Int) async throws {
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = queueWidth
    let inputs = (0..<12).map { String(repeating: "reply \($0) 设计 🌱\n", count: 100) }
    let replies = inputs.map { MockTransport.Reply(200, $0, chunkSize: 17) }
    let mock = MockTransport(replies, delegateQueue: queue)
    let request = URLRequest(url: try #require(URL(string: mock.endpoint)))
    let outputs = try await withThrowingTaskGroup(of: Data.self) { group in
        for _ in inputs {
            group.addTask {
                try await HTTPTransport.readBody(for: request, in: mock.session, validate: ProviderHTTPFailure.validate)
            }
        }
        var received = [Data]()
        for try await body in group { received.append(body) }
        return received
    }
    #expect(outputs.count == inputs.count)
    #expect(Set(outputs) == Set(inputs.map { Data($0.utf8) }))
    #expect(mock.calls.count == inputs.count)
}

@Test func responseBodyChecksStatusBeforeSizeAndCountsEveryChunk() async throws {
    let mock = MockTransport([
        .init(429, "private-error", holdOpen: true, headers: ["Retry-After": "15", "Content-Length": "50000000"]),
        .init(200, "12345", holdOpen: true, headers: ["Content-Length": "1"], chunkSize: 1),
        .init(200, "", headers: ["Content-Length": "0"]),
    ])
    let request = URLRequest(url: try #require(URL(string: mock.endpoint)))
    do {
        _ = try await HTTPTransport.readBody(for: request, in: mock.session, limit: 4, validate: ProviderHTTPFailure.validate)
        Issue.record("An error must not be returned as a body")
    } catch let failure as ProviderHTTPFailure {
        #expect(failure.status == 429 && failure.retryAfter == 15)
    }
    do {
        _ = try await HTTPTransport.readBody(for: request, in: mock.session, limit: 4, validate: ProviderHTTPFailure.validate)
        Issue.record("A short declared length must not bypass the decoded byte cap")
    } catch let error as AIServiceError {
        #expect(error.localizedDescription == HTTPTransport.responseTooLarge.localizedDescription)
    }
    let empty = try await HTTPTransport.readBody(for: request, in: mock.session, limit: 0, validate: ProviderHTTPFailure.validate)
    #expect(empty.isEmpty)
    #expect(mock.calls.count == 3)
}

@MainActor
@Test func cancellingOneBodyReleasesItsReceiverAndLeavesTheSessionUsable() async throws {
    let mock = MockTransport([.init(200, "pending", holdOpen: true), .init(200, "other"), .init(200, "after")])
    let request = URLRequest(url: try #require(URL(string: mock.endpoint)))
    let pending = Task {
        try await HTTPTransport.readBody(for: request, in: mock.session, validate: ProviderHTTPFailure.validate)
    }
    defer { pending.cancel() }
    try await waitForAppState { mock.calls.count == 1 }
    weak var receiver: AnyObject?
    do {
        let active = await mock.session.allTasks
        let task = try #require(active.first)
        receiver = task.delegate
        #expect(receiver is EndpointDelegate && receiver !== mock.session.delegate)
    }
    let other = try await HTTPTransport.readBody(for: request, in: mock.session, validate: ProviderHTTPFailure.validate)
    #expect(other == Data("other".utf8))
    pending.cancel()
    do {
        _ = try await pending.value
        Issue.record("Cancellation must not return a partial body")
    } catch {
        #expect(error is CancellationError || (error as? URLError)?.code == .cancelled)
    }
    try await waitForAppState { receiver == nil }
    let after = try await HTTPTransport.readBody(for: request, in: mock.session, validate: ProviderHTTPFailure.validate)
    #expect(after == Data("after".utf8))
    #expect(mock.calls.count == 3)
}
