import Foundation
import Testing
@testable import OneclickAI

@Test func ambiguousParameterNamesStopBeforeReadingCredentials() async throws {
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    provider.isEnabled = true
    provider.baseURL = "https://demo.invalid/private"
    provider.credential = CredentialReference(endpoint: provider.baseURL)
    let backend = MemoryCredentials()
    let vault = CredentialVault(backend: backend)
    let agent = AIAgent.defaults[0]
    let message = tr("模型参数名的 Unicode 写法冲突。请在供应商设置中重命名或停用其中一个参数。")
    for (left, right) in [
        ("café", "cafe\u{301}"), ("private.cafe\u{301}", "private.café"),
        ("meta.café.one", "meta.cafe\u{301}.two"), ("K", "\u{212A}")
    ] {
        provider.modelParameters = [
            .init(key: left, valueType: .string, stringValue: "first"),
            .init(key: right, valueType: .string, stringValue: "second")
        ]
        #expect(provider.setupIssue(for: agent) == message)
        let configuration = ProviderQuery.Configuration(agent: agent, services: [provider], mode: .showFloatingPanel,
                                                        compare: false, maximumConcurrent: 2)
        #expect(configuration.setupIssue == message)
        let client = OpenAICompatibleService(config: provider, vault: vault)
        #expect(throws: AIServiceError.self) { try client.requestIdentity(for: agent) }
        do {
            _ = try await client.transform(text: "fixture", agent: agent)
            Issue.record("Ambiguous parameters reached execution")
        } catch {
            #expect(error.localizedDescription == message)
        }
    }
    #expect(backend.accessCount == 0)
}

@Test func parameterConflictChecksRespectAgentOverridesAndExactDuplicates() throws {
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    let left = AIModelParameterDefinition(key: "one.café", valueType: .integer, integerValue: 1)
    let right = AIModelParameterDefinition(key: "one.cafe\u{301}", valueType: .integer, integerValue: 2)
    provider.modelParameters = [
        left, right, .init(key: left.key, valueType: .integer, integerValue: 3),
        .init(key: "two.cafe\u{301}", valueType: .integer, integerValue: 4)
    ]
    var agent = AIAgent.defaults[0]
    let disabled = AgentServiceParameterOverride(parameterID: right.id, isEnabled: false)
    agent.serviceBindings = [.init(serviceID: provider.id, parameterOverrides: [disabled])]
    #expect(provider.setupIssue(for: agent) == nil)
    let request = try OpenAICompatibleService(config: provider).requestIdentity(for: agent)
    let body = try #require(JSONSerialization.jsonObject(with: request.payload) as? [String: Any])
    let one = try #require(body["one"] as? [String: Int])
    let two = try #require(body["two"] as? [String: Int])
    #expect(one["café"] == 3 && one.keys.first?.utf8.elementsEqual("café".utf8) == true)
    #expect(two["café"] == 4 && two.keys.first?.utf8.elementsEqual("cafe\u{301}".utf8) == true)
    agent.serviceBindings[0].parameterOverrides[0].isEnabled = true
    #expect(provider.setupIssue(for: agent) != nil)
}

@MainActor
@Test func workbenchProviderGuidanceMatchesRequestConstruction() throws {
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    provider.isEnabled = true
    let agent = AIAgent.defaults[0]
    let valid = "https://demo.invalid:8443/private?key=fixture"
    let badAddress = tr("请检查地址、协议和端口。")
    let missingModel = tr("请先在供应商设置中填写模型名称。")

    // Edit a single provider in place. Constructing the request identity is
    // local and exercises the same URL and model rules as a real submission.
    for (address, model, issue) in [
        ("", "demo", badAddress),
        ("https://demo.invalid:0/private?key=fixture", "demo", badAddress),
        ("https://demo.invalid/with space", "demo", badAddress),
        (valid, "  \n", missingModel),
        (valid, "demo", nil),
        ("http://[::1]:11434/v1", "demo", nil),
    ] {
        provider.baseURL = address
        provider.model = model
        #expect(provider.setupIssue == issue)
        let client = OpenAICompatibleService(config: provider)
        if issue == nil {
            _ = try client.requestIdentity(for: agent)
        } else {
            #expect(throws: AIServiceError.self) { try client.requestIdentity(for: agent) }
        }
    }
}
