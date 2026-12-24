import Foundation
import Testing
@testable import OneclickAI

private func providers(_ count: Int) -> [AIServiceConfig] {
    (0..<count).map { index in
        var config = AIServiceConfig.preset(kind: .openAI, priority: index)
        config.baseURL = "https://provider-\(index).invalid/v1"
        config.isEnabled = true
        config.model = "model-\(index)"
        return config
    }
}

@Test func queryRespectsExclusionsAndDistinctCredentials() {
    var services = providers(3)
    services[0].isEnabled = false
    var agent = AIAgent.defaults[0]
    agent.excludedServiceIDs = [services[1].id]
    var duplicate = services[2]
    duplicate.id = UUID()
    duplicate.displayName = "Second name for the same request"
    services.append(duplicate)
    var separate = duplicate
    separate.id = UUID()
    separate.credential = CredentialReference(endpoint: separate.baseURL)
    services.append(separate)
    let query = ProviderQuery(agent: agent, services: services, mode: .showFloatingPanel, compare: true, maximumConcurrent: 6)
    #expect(query.services.map(\.id) == [services[2].id, separate.id])
    #expect(query.duplicateCount == 1 && query.limit == 2)
    let onlyOne = ProviderQuery(agent: agent, services: Array(services.dropLast()), mode: .showFloatingPanel,
                                compare: true, maximumConcurrent: 3)
    #expect(onlyOne.services.count == 1 && !onlyOne.compares)
}

@MainActor
@Test(arguments: [AIResultHandlingMode.appendAfterSelection, .replaceSelection, .showFloatingPanel])
func autoWriteAndSequentialRequestsStopAfterFirstSuccess(mode: AIResultHandlingMode) async throws {
    let response = #"{"choices":[{"message":{"content":"ready"},"finish_reason":"stop"}]}"#
    let mock = MockTransport([.init(401, "denied"), .init(200, response), .init(200, response)])
    let services = (0..<3).map { index in
        var config = mock.provider(stream: false)
        config.model = "model-\(index)"
        return config
    }
    let query = ProviderQuery(agent: AIAgent.defaults[0], services: services, mode: mode,
                              compare: mode != .showFloatingPanel, maximumConcurrent: 4)
    #expect(query.limit == 1)
    let bundle = try await query.run("plain input", request: { service, text, agent, preview in
        try await OpenAICompatibleService(config: service, session: mock.session)
            .streamTransform(text: text, agent: agent, onUpdate: preview)
    })
    #expect(bundle.primary.service.id == services[1].id)
    #expect(bundle.primary.text == "ready")
    #expect(bundle.parallelResults.isEmpty)
    #expect(mock.calls.compactMap { $0.json?["model"] as? String } == ["model-0", "model-1"])
}

/// Hold the first request until the rest have drained, independent of scheduling order.
private actor ReplyGate {
    var open = false
    func release() { open = true }
    func wait() async throws {
        let deadline = ContinuousClock.now + .seconds(15)
        while !open {
            guard ContinuousClock.now < deadline else { throw URLError(.timedOut) }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}

@MainActor
@Test(arguments: [1, 3, 10])
func comparisonLimitsConcurrencyAndKeepsPriorityOrder(configured: Int) async throws {
    let services = providers(7)
    let gate = ReplyGate()
    let query = ProviderQuery(agent: AIAgent.defaults[0], services: services, mode: .showFloatingPanel,
                              compare: true, maximumConcurrent: configured)
    var active = Set<Int>()
    var peak = 0
    var completed = [Int]()
    var previews = [Int: String]()
    let result = try await query.run("demo", request: { config, text, _, preview in
        if config.priority == 0 { try await gate.wait() }
        if config.priority == 2 { throw AIServiceError.httpError(401, "denied") }
        await preview("preview \(config.priority)")
        return .init(text: "\(text) \(config.priority)", service: config, rawText: "raw")
    }, onUpdate: { index, event in
        switch event {
        case .started:
            active.insert(index)
            peak = max(peak, active.count)
        case .preview(let text):
            #expect(active.contains(index))
            previews[index] = text
        case .finished(let row, let count):
            #expect(active.remove(index) != nil)
            completed.append(index)
            #expect(count == completed.count)
            #expect(row.service.id == services[index].id)
            if count == services.count - 1 { Task { await gate.release() } }
        }
    })
    #expect(active.isEmpty && peak == min(4, max(2, configured)))
    #expect(completed.last == 0 && completed.count == services.count)
    #expect(result.parallelResults.map(\.id) == services.map(\.id))
    #expect(result.parallelResults[2].errorMessage?.contains("401") == true)
    #expect(previews.count == 6 && previews[0] == "preview 0")
    let firstSuccess = try #require(completed.first { $0 != 2 })
    #expect(result.primary.service.id == services[firstSuccess].id)
    #expect(result.parallelResults.filter(\.isPrimary).map(\.id) == [result.primary.service.id])
}

@MainActor
@Test func cancellingAComparisonNeverStartsTheQueue() async throws {
    let gate = ReplyGate()
    let query = ProviderQuery(agent: AIAgent.defaults[0], services: providers(8), mode: .showFloatingPanel,
                              compare: true, maximumConcurrent: 2)
    var started = [Int]()
    var completed = 0
    let task = Task {
        try await query.run("demo", request: { config, text, _, _ in
            try await gate.wait()
            return .init(text: text, service: config, rawText: text)
        }, onUpdate: { index, event in
            switch event {
            case .started: started.append(index)
            case .finished: completed += 1
            case .preview: break
            }
        })
    }
    try await waitForAppState { started.count >= 2 }
    task.cancel()
    await #expect(throws: CancellationError.self) { _ = try await task.value }
    #expect(started == [0, 1] && completed == 0)
}

@MainActor
@Test func cancelledProviderDoesNotFallThroughToAnotherRecipient() async {
    let query = ProviderQuery(agent: AIAgent.defaults[0], services: providers(3), mode: .replaceSelection,
                              compare: false, maximumConcurrent: 2)
    var started = [Int]()
    do {
        _ = try await query.run("demo", request: { _, _, _, _ in throw URLError(.cancelled) },
                                onUpdate: { index, event in if case .started = event { started.append(index) } })
        Issue.record("Expected cancellation")
    } catch {
        #expect(error is CancellationError)
    }
    #expect(started == [0])
}

@Test func onlyThisProviderStaysRestrictedAcrossRestartsAndNewProviders() throws {
    let all = providers(4)
    var agent = AIAgent.defaults[0]
    let chosen = all[0].id
    let existing = Array(all.prefix(2))
    agent.useOnly([chosen], among: existing.map(\.id))

    func plan(_ services: [AIServiceConfig]) -> [UUID] {
        ProviderQuery(agent: agent, services: services, mode: .showFloatingPanel, compare: true,
                      maximumConcurrent: 4).services.map(\.id)
    }
    let saved = try JSONEncoder().encode(agent)
    agent = try JSONDecoder().decode(AIAgent.self, from: saved)
    #expect(plan(all) == [chosen])
    #expect(plan(Array(all.dropFirst())).isEmpty)
    agent.setIncluded(true, serviceID: all[2].id)
    #expect(plan(all) == [chosen, all[2].id])
    agent.setIncluded(false, serviceID: chosen)
    agent.setIncluded(false, serviceID: all[2].id)
    let empty = try JSONEncoder().encode(agent)
    agent = try JSONDecoder().decode(AIAgent.self, from: empty)
    #expect(plan(all).isEmpty)
    agent.includeAllProviders()
    #expect(plan(all) == all.map(\.id))
}

@Test func legacyExclusionsStillAcceptNewProvidersAndCorruptRestrictionsFailClosed() throws {
    let all = providers(3)
    var agent = AIAgent.defaults[0]
    agent.excludedServiceIDs = [all[0].id]
    let saved = try JSONEncoder().encode(agent)
    let decoded = try JSONDecoder().decode(AIAgent.self, from: saved)
    #expect(!decoded.isServiceIncluded(all[0].id) && decoded.isServiceIncluded(all[2].id))
    var json = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
    #expect(json["allowedServiceIDs"] == nil)
    json["allowedServiceIDs"] = ["unreadable identifier"]
    let damaged = try JSONSerialization.data(withJSONObject: json)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(AIAgent.self, from: damaged) }
    json["allowedServiceIDs"] = [String]()
    let empty = try JSONSerialization.data(withJSONObject: json)
    let restricted = try JSONDecoder().decode(AIAgent.self, from: empty)
    #expect(all.allSatisfy { !restricted.isServiceIncluded($0.id) })
}

@MainActor
@Test func workbenchCannotSendToAProviderOutsideTheAgentsAllowedList() async throws {
    let transport = MockTransport([])
    let service = transport.provider()
    var agent = AIAgent.defaults[0]
    agent.useOnly([UUID()], among: [])
    let model = WorkbenchModel()
    model.select(WorkbenchModel.Mode.agent)
    model.run(agent: agent, service: service, session: transport.session)
    #expect(!model.isRunning && transport.calls.isEmpty)
}

@MainActor
private final class DelayedProviderPreview {
    var send: OpenAICompatibleService.Preview?
    func retain(_ preview: @escaping OpenAICompatibleService.Preview) { send = preview }
}

@MainActor
@Test func failedAndCompletedProvidersCannotPublishLatePreviews() async throws {
    let query = ProviderQuery(agent: AIAgent.defaults[0], services: providers(2), mode: .showFloatingPanel,
                              compare: false, maximumConcurrent: 1)
    let delayed = DelayedProviderPreview()
    var previews = [String]()
    let bundle = try await query.run("draft", request: { config, _, _, preview in
        if config.priority == 0 {
            await delayed.retain(preview)
            await preview("first preview")
            throw AIServiceError.emptyResponse
        }
        await delayed.send?("failed provider revived during fallback")
        await delayed.retain(preview)
        await preview("second preview")
        return .init(text: "done", service: config, rawText: "done")
    }, onUpdate: { _, update in
        if case .preview(let text) = update { previews.append(text) }
    })
    delayed.send?("late preview after success")
    #expect(bundle.primary.applyText == "done")
    #expect(previews == ["first preview", "second preview"])
}

@MainActor
@Test func cancelledProviderCannotSendPreviewsIntoANewPanel() async throws {
    let query = ProviderQuery(agent: AIAgent.defaults[0], services: providers(1), mode: .showFloatingPanel,
                              compare: false, maximumConcurrent: 1)
    let delayed = DelayedProviderPreview()
    let gate = ReplyGate()
    var previews = [String]()
    let task = Task {
        try await query.run("draft", request: { config, _, _, preview in
            await delayed.retain(preview)
            try await gate.wait()
            return .init(text: "done", service: config, rawText: "done")
        }, onUpdate: { _, update in
            if case .preview(let text) = update { previews.append(text) }
        })
    }
    try await waitForAppState { delayed.send != nil }
    task.cancel()
    // This task is still active. The cancelled query hasn't resumed on
    // the main actor yet, so it hasn't retired the provider's callback.
    delayed.send?("preview while cancellation drains")
    await #expect(throws: CancellationError.self) { _ = try await task.value }
    delayed.send?("late preview from a different task")
    #expect(previews.isEmpty)
}
