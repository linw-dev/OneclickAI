import Foundation
import Testing
@testable import OneclickAI

@MainActor
@Test func damagedProviderListKeepsAgentOverridesButDeletedProvidersAreRemoved() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    let parameter = try #require(service.modelParameters.first)
    let override = AgentServiceParameterOverride(parameterID: parameter.id, isEnabled: true, doubleValue: 0.7)
    let binding = AgentServiceBinding(serviceID: service.id, parameterOverrides: [override])
    let key = PreferenceKeys.serviceConfigs
    let damaged = Data("unknown provider format".utf8)
    fixture.defaults.set(damaged, forKey: key)
    let broken = fixture.registry()
    #expect(broken.isDamaged && broken.enabledServices.isEmpty)
    let kept = broken.reconciledBindings([binding]) { _, _ in
        Issue.record("Cannot rebuild overrides without the saved provider")
        return binding
    }
    #expect(kept == [binding])
    #expect(fixture.defaults.data(forKey: key) == damaged)

    fixture.store.saveCodable([service], forKey: key)
    let restored = fixture.registry()
    let surviving = restored.reconciledBindings([binding, .init(serviceID: UUID())]) { current, _ in current }
    #expect(surviving == [binding])
    fixture.store.saveCodable([AIServiceConfig](), forKey: key)
    let empty = fixture.registry().reconciledBindings([binding]) { current, _ in current }
    #expect(empty.isEmpty)
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func duplicateParameterIDsKeepTheOriginalArchivesReadOnly() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    let parameter = try #require(service.modelParameters.first)
    service.modelParameters.append(parameter)
    let providers = try JSONEncoder().encode([service])
    fixture.defaults.set(providers, forKey: PreferenceKeys.serviceConfigs)
    let registry = fixture.registry()
    #expect(registry.isDamaged && registry.enabledServices.isEmpty)
    registry.setEnabled(true, for: service.id)
    #expect(fixture.defaults.data(forKey: PreferenceKeys.serviceConfigs) == providers)

    var agent = AIAgent.defaults[0]
    let override = AgentServiceParameterOverride.fromDefinition(parameter)
    agent.serviceBindings = [.init(serviceID: service.id, parameterOverrides: [override, override])]
    let agents = try JSONEncoder().encode([agent])
    fixture.defaults.set(agents, forKey: PreferenceKeys.agents)
    let manager = AIAgentManager(store: fixture.store)
    #expect(manager.isDamaged && manager.agents.isEmpty)
    manager.upsert(AIAgent.defaults[0])
    #expect(fixture.defaults.data(forKey: PreferenceKeys.agents) == agents)
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func damagedAgentSettingsNeverCreateUnrestrictedDefaultsOrOverwriteData() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let agent = AIAgent.defaults[0]
    let encoded = try JSONEncoder().encode(agent)
    var invalid = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    invalid["excludedServiceIDs"] = NSNull()
    let documents = [
        Data("not JSON".utf8), Data("[]".utf8),
        try JSONEncoder().encode([agent, agent]),
        try JSONSerialization.data(withJSONObject: [invalid]),
    ]
    for document in documents {
        fixture.defaults.set(document, forKey: PreferenceKeys.agents)
        let manager = AIAgentManager(store: fixture.store)
        #expect(manager.isDamaged && manager.agents.isEmpty)
        manager.update(agent)
        manager.upsert(agent)
        manager.delete(agent)
        manager.retryLoading()
        #expect(manager.isDamaged && manager.agents.isEmpty)
        #expect(fixture.defaults.data(forKey: PreferenceKeys.agents) == document)
        #expect(fixture.backend.accessCount == 0)
    }
}

@MainActor
@Test func reloadingRestoredAgentsRetainsRestrictedProvidersAndEdits() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    fixture.defaults.set("invalid storage type", forKey: PreferenceKeys.agents)
    let manager = AIAgentManager(store: fixture.store)
    #expect(manager.isDamaged && manager.agents.isEmpty)
    var restored = AIAgent.defaults[0]
    let chosen = UUID()
    restored.useOnly([chosen], among: [chosen, UUID()])
    fixture.store.saveCodable([restored], forKey: PreferenceKeys.agents)
    manager.retryLoading()
    #expect(!manager.isDamaged && manager.agents.count == 1)
    restored.name = "Draft helper"
    manager.update(restored)
    manager.update(AIAgent.defaults[1])
    manager.delete(restored)
    let restarted = AIAgentManager(store: fixture.store)
    let first = try #require(restarted.agents.first)
    #expect(restarted.agents.count == 1 && first.name == "Draft helper")
    #expect(first.isServiceIncluded(chosen) && !first.isServiceIncluded(UUID()))
}

@MainActor
@Test func freshAgentsCanBeEditedWithoutOverwritingOtherPreferences() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    fixture.defaults.set("keep", forKey: "oneclickai.appAssignments")
    let manager = AIAgentManager(store: fixture.store)
    #expect(!manager.isDamaged && !manager.agents.isEmpty)
    #expect(fixture.defaults.data(forKey: PreferenceKeys.agents) == nil)
    let new = AIAgent(id: UUID(), name: "Polish a draft", systemPrompt: "Help.", temperature: 0, maxTokens: 64)
    manager.upsert(new)
    let restarted = AIAgentManager(store: fixture.store)
    #expect(restarted.agents.last?.id == new.id)
    #expect(fixture.defaults.string(forKey: "oneclickai.appAssignments") == "keep")
}
