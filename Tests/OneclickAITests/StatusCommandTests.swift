import Foundation
import Testing
@testable import OneclickAI

private func launcherProvider() -> AIServiceConfig {
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    service.isEnabled = true
    service.baseURL = "https://example.invalid/v1"
    return service
}

@Test func fanKeepsStableDirectionsAndSwapsOnlyThePreferredAgent() {
    let agents = AIAgent.defaults
    let provider = launcherProvider()
    let normal = StatusCommandCatalog(agents: agents, services: [provider])
    let order: [StatusCommand.ID] = [.agent(AIAgent.codeExplainID), .agent(AIAgent.polishID),
                                     .agent(AIAgent.translateID), .agent(AIAgent.summaryID), .more]
    #expect(normal.fan.compactMap { $0?.id } == order)
    #expect(normal.commands.first == normal.fan[2])
    #expect(!normal.commands.contains { $0.id == .more })
    let pinned = StatusCommandCatalog(agents: agents, services: [provider], selectedAgentID: AIAgent.polishID)
    var swapped = order
    swapped.swapAt(1, 2)
    #expect(pinned.fan.compactMap { $0?.id } == swapped)
    #expect(pinned.commands.first?.id == .agent(AIAgent.polishID))
}

@Test func fanDoesNotSubstituteAnotherAgentWhenThePreferredOneCannotRun() {
    var agents = AIAgent.defaults
    let valid = launcherProvider()
    agents[0].useOnly([], among: [valid.id])
    let catalog = StatusCommandCatalog(agents: agents, services: [valid])
    #expect(catalog.fan[2]?.id == .setupAgents)
    #expect(!catalog.commands.contains { $0.id == .agent(AIAgent.translateID) })
    #expect(catalog.commands.contains { $0.id == .agent(AIAgent.polishID) })

    var incomplete = launcherProvider()
    incomplete.model = ""
    let unavailable = StatusCommandCatalog(agents: AIAgent.defaults, services: [incomplete])
    #expect(unavailable.fan[2]?.id == .setupServices)
    let fallback = StatusCommandCatalog(agents: AIAgent.defaults, services: [incomplete, valid])
    #expect(fallback.fan[2]?.id == .agent(AIAgent.translateID))
    let damaged = StatusCommandCatalog(agents: AIAgent.defaults, services: [valid], agentsDamaged: true)
    #expect(damaged.fan[2]?.id == .setupAgents)
    #expect(damaged.matching("fanyi").isEmpty)
}

@Test func launcherKeepsWorkflowsExplicitAndAvailableWithoutAIProviders() {
    let valid = CustomWorkflow(name: "Send note", endpointURL: "https://example.invalid/private-address")
    let invalid = CustomWorkflow(name: "Unfinished")
    var disabled = launcherProvider()
    disabled.isEnabled = false
    let setup = StatusCommandCatalog(agents: AIAgent.defaults, services: [disabled], workflows: [valid, invalid])
    #expect(setup.fan[2]?.id == .palette)
    #expect(setup.commands.contains { $0.id == .setupServices })
    #expect(!setup.fan.contains { $0?.id == .workflow(valid.id) })
    #expect(setup.matching(" send   HTTP ").map(\.id) == [.workflow(valid.id)])
    #expect(setup.matching("private-address").isEmpty)
    #expect(setup.matching("Unfinished").isEmpty)
    #expect(setup.fan.compactMap { $0 }.count == 5)
    #expect(Set(setup.commands.map(\.id)).count == setup.commands.count)
    let paused = StatusCommandCatalog(agents: [], services: [], workflows: [valid], workflowsBlocked: true)
    #expect(!paused.commands.contains { $0.id == .workflow(valid.id) })
}

@Test func launcherSearchRanksTitlesAndNeverIndexesAgentPrompts() {
    var custom = AIAgent.defaults[0]
    custom.id = UUID()
    custom.name = "Daily review"
    custom.systemPrompt = "Private prompt"
    let exact = CustomWorkflow(id: custom.id, name: "Review", endpointURL: "https://example.invalid/")
    let prefix = CustomWorkflow(name: "Review draft", endpointURL: "https://example.invalid/")
    let catalog = StatusCommandCatalog(agents: AIAgent.defaults + [custom], services: [launcherProvider()],
                                       workflows: [prefix, exact])
    let ranked: [StatusCommand.ID] = [.workflow(exact.id), .workflow(prefix.id), .agent(custom.id)]
    #expect(catalog.matching("  ReView\n").map(\.id) == ranked)
    #expect(catalog.matching("private prompt").isEmpty)
    #expect(catalog.matching(" \t") == catalog.commands)
    #expect(catalog.matching("翻译").first?.id == .agent(AIAgent.translateID))
    #expect(catalog.matching("POLISH").first?.id == .agent(AIAgent.polishID))
    #expect(catalog.matching("daiMaJieShi").first?.id == .agent(AIAgent.codeExplainID))
    #expect(catalog.matching("agent 总结").first?.id == .agent(AIAgent.summaryID))
}

@Test func processingMenuOffersCancellationAndNoSecondRequest() {
    let workflow = CustomWorkflow(name: "Send", endpointURL: "https://example.invalid/")
    let busy = StatusCommandCatalog(agents: AIAgent.defaults, services: [launcherProvider()],
                                    workflows: [workflow], isProcessing: true)
    #expect(busy.fan[2]?.id == .cancel)
    #expect(busy.commands.first?.id == .cancel)
    let safe: Set<StatusCommand.ID> = [.cancel, .history, .settings, .details]
    #expect(Set(busy.commands.map(\.id)) == safe)
    #expect(Set(busy.fan.compactMap { $0?.id }) == safe.union([.more]))
}

@Test func librarySearchMatchesActionNamesAliasesAndTypesOnly() {
    var ai = AIAgent.defaults[0]
    ai.systemPrompt = "private-instructions"
    let workflow = CustomWorkflow(id: ai.id, name: "Ticket", endpointURL: "https://private-host.invalid")
    #expect(LibraryCategory.ai.matches(.agent(ai), query: "  AI  fy "))
    #expect(!LibraryCategory.ai.matches(.workflow(workflow), query: ""))
    #expect(LibraryCategory.http.matches(.workflow(workflow), query: " http tick "))
    #expect(!LibraryCategory.http.matches(.agent(ai), query: ""))
    #expect(LibraryCategory.all.matches(.workflow(workflow), query: "工作流"))
    #expect(!LibraryCategory.all.matches(.workflow(workflow), query: "private-host"))
    #expect(!LibraryCategory.all.matches(.agent(ai), query: "private-instructions"))
}
