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
@Test func exactAgentParametersSurviveRestartAndKeepTheOriginalStringFormat() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let before = "café", after = "cafe\u{301}"
    let registry = fixture.registry()
    var service = try #require(registry.services.first)
    let parameter = AIModelParameterDefinition(key: before, valueType: .string, stringValue: before)
    service.modelParameters = [parameter]
    registry.update(service)
    var agent = AIAgent.defaults[0]
    agent.systemPrompt = before
    agent.serviceBindings = [.init(serviceID: service.id, parameterOverrides: [.fromDefinition(parameter)])]
    let manager = AIAgentManager(store: fixture.store)
    manager.update(agent)

    service.modelParameters[0].key = after
    registry.update(service)
    #expect(registry.services.first?.modelParameters.first?.key.utf8.elementsEqual(after.utf8) == true)
    service.modelParameters[0].stringValue = after
    registry.update(service)
    agent.systemPrompt = after
    manager.update(agent)
    #expect(manager.agents.first?.systemPrompt.utf8.elementsEqual(after.utf8) == true)
    agent.serviceBindings[0].parameterOverrides[0].stringValue = after
    manager.update(agent)

    let saved = try #require(fixture.registry().services.first?.modelParameters.first)
    let restored = try #require(AIAgentManager(store: fixture.store).agents.first)
    let override = try #require(restored.serviceBindings.first?.parameterOverrides.first)
    struct Legacy: Decodable { let key: String?, stringValue: String }
    let definition = try JSONDecoder().decode(Legacy.self, from: JSONEncoder().encode(saved))
    let value = try JSONDecoder().decode(Legacy.self, from: JSONEncoder().encode(override))
    #expect(definition.key?.utf8.elementsEqual(after.utf8) == true)
    #expect(definition.stringValue.utf8.elementsEqual(after.utf8))
    #expect(value.stringValue.utf8.elementsEqual(after.utf8))
    #expect(restored.systemPrompt.utf8.elementsEqual(after.utf8))
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func malformedAllowListsAndNullRequestFieldsPreserveTheEntireArchive() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    func archive<T: Encodable>(_ first: T, _ second: T, replacing key: String, with value: Any) throws -> Data {
        let data = try JSONEncoder().encode([first, second])
        var rows = try #require(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        rows[0][key] = value
        return try JSONSerialization.data(withJSONObject: rows)
    }

    let agents = AIAgent.defaults
    var sibling = agents[1]
    sibling.name = "Edited sibling"
    let damagedLists: [Any] = [NSNull(), ["unreadable"], [UUID().uuidString, "unreadable"], ["future": true]]
    for key in ["allowedServiceIDs", "serviceBindings", "temperatureEnabled", "maxTokensEnabled"] {
        for value in (key == "allowedServiceIDs" ? damagedLists : [NSNull()]) {
            let data = try archive(agents[0], agents[1], replacing: key, with: value)
            fixture.defaults.set(data, forKey: PreferenceKeys.agents)
            let manager = AIAgentManager(store: fixture.store)
            #expect(manager.isDamaged && manager.agents.isEmpty, "\(key)")
            manager.update(sibling)
            manager.retryLoading()
            #expect(manager.isDamaged && manager.agents.isEmpty, "\(key)")
            #expect(fixture.defaults.data(forKey: PreferenceKeys.agents) == data, "\(key)")
        }
    }

    let provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    let providers = try archive(provider, .preset(kind: .openAI, priority: 1), replacing: "modelParameters", with: NSNull())
    fixture.defaults.set(providers, forKey: PreferenceKeys.serviceConfigs)
    let registry = fixture.registry()
    #expect(registry.isDamaged && registry.enabledServices.isEmpty)
    registry.setEnabled(true, for: provider.id)
    #expect(fixture.defaults.data(forKey: PreferenceKeys.serviceConfigs) == providers)

    let workflow = CustomWorkflow(name: "PATCH", endpointURL: "https://workflow.invalid", httpMethod: .patch)
    for key in ["id", "endpointURL", "httpMethod", "requestBodyMode", "responseBodyMode",
                "responseTextExtractionMode", "allowsInsecureTLS", "customHeaders", "requestBodyTemplate",
                "responseDisplayPath", "responseApplyPath", "responseErrorPath"] {
        let data = try archive(workflow, CustomWorkflow(name: "Other"), replacing: key, with: NSNull())
        fixture.defaults.set(data, forKey: PreferenceKeys.customWorkflows)
        let manager = fixture.manager()
        #expect(manager.isDamaged && !manager.canEdit && manager.workflows.isEmpty, "\(key)")
        manager.upsert(CustomWorkflow(name: "Ignored"))
        #expect(fixture.defaults.data(forKey: PreferenceKeys.customWorkflows) == data, "\(key)")
    }
    #expect(fixture.backend.accessCount == 0)
}

@Test func missingLegacyFieldsAndOptionalCredentialsRemainReadable() throws {
    let workflow = try JSONDecoder().decode(CustomWorkflow.self, from: Data(#"{"apiKey":null}"#.utf8))
    #expect(workflow.httpMethod == .post && workflow.customHeaders.isEmpty && !workflow.allowsInsecureTLS)
    #expect(workflow.requestBodyTemplate == CustomWorkflow.defaultBodyTemplate)
    let header = CustomWorkflowHeader(name: "X-Optional")
    let encoded = try JSONEncoder().encode(header)
    var fields = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    fields["credential"] = NSNull()
    let restored = try JSONDecoder().decode(CustomWorkflowHeader.self, from: JSONSerialization.data(withJSONObject: fields))
    #expect(restored.credential == nil && restored == header)

    let agent = try JSONEncoder().encode(AIAgent.defaults[0])
    var row = try #require(JSONSerialization.jsonObject(with: agent) as? [String: Any])
    for key in ["serviceBindings", "excludedServiceIDs", "allowedServiceIDs", "temperatureEnabled", "maxTokensEnabled"] {
        row.removeValue(forKey: key)
    }
    let legacy = try JSONDecoder().decode(AIAgent.self, from: JSONSerialization.data(withJSONObject: row))
    #expect(legacy.temperatureEnabled && legacy.maxTokensEnabled && legacy.serviceBindings.isEmpty)
    #expect(legacy.isServiceIncluded(UUID()))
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
