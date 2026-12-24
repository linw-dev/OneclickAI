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
    let spelling = tr("模型参数名的 Unicode 写法冲突。请在供应商设置中重命名或停用其中一个参数。")
    let shape = tr("同一模型参数不能既是值又包含子参数。请重命名或停用其中一个参数。")
    for (left, right, message) in [
        ("café", "cafe\u{301}", spelling), ("private.cafe\u{301}", "private.café", spelling),
        ("meta.café.one", "meta.cafe\u{301}.two", spelling), ("K", "\u{212A}", spelling),
        ("options", " options . .size", shape), ("options.group.size", "options.group", shape)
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

@Test func modelParameterWarningsMatchTheFieldsWrittenToTheRequest() throws {
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    provider.supportsStructuredOutput = false
    provider.modelParameters = []
    let agent = AIAgent.defaults[0]
    func payload() throws -> Data {
        try OpenAICompatibleService(config: provider).requestIdentity(for: agent).payload
    }
    let baseline = try payload()
    let twelve = (1...12).map { "part\($0)" }.joined(separator: ".")
    var parameter = AIModelParameterDefinition(key: "", valueType: .integer, integerValue: 23)
    for key in ["  . \n . ", "model.version", ". .MESSAGES.test", " .\t .Stream.enabled",
                "response_format\n .hint", ".\n.response_format.extra", twelve + ".tooDeep"] {
        parameter.key = key
        #expect(parameter.requestPath.warning != nil)
        #expect(parameter.key.utf8.elementsEqual(key.utf8))
        provider.modelParameters = [parameter]
        #expect(try payload() == baseline)
    }

    parameter.key = " . \n .\(twelve).."
    #expect(parameter.requestPath.warning == nil)
    provider.modelParameters = [parameter, .init(key: " options . .model ", valueType: .integer, integerValue: 7)]
    let body = try #require(JSONSerialization.jsonObject(with: payload()) as? [String: Any])
    let options = try #require(body["options"] as? [String: Int])
    #expect(options["model"] == 7)
    var value: Any = body
    for level in 1...12 {
        let field = try #require(value as? [String: Any])
        value = try #require(field["part\(level)"])
    }
    #expect(value as? Int == 23)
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
