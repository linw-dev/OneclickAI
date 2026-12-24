import Testing
@testable import OneclickAI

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
        #expect(WorkbenchView.providerSetupIssue(provider) == issue)
        let client = OpenAICompatibleService(config: provider)
        if issue == nil {
            _ = try client.requestIdentity(for: agent)
        } else {
            #expect(throws: AIServiceError.self) { try client.requestIdentity(for: agent) }
        }
    }
}
