import Foundation
import Testing
@testable import OneclickAI

@Test func providerHeaderGuidanceTracksCredentialAndHeaderEdits() throws {
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    service.baseURL = "https://example.invalid/v1"
    service.model = "sample"
    service.apiKeyHeaderName = "Host"
    // A keyless endpoint never sends the authorization header.
    #expect(service.authorizationHeaderIssue == nil && service.setupIssue == nil)
    service.credential = CredentialReference(id: service.id, endpoint: service.endpointURLString)
    for name in ["Host", "content-LENGTH", "Transfer-Encoding", "Bad Header"] {
        service.apiKeyHeaderName = name
        let issue = try #require(service.authorizationHeaderIssue)
        #expect(service.setupIssue == issue)
        #expect(throws: AIServiceError.self) { try service.validateAuthorizationHeader() }
    }
    service.apiKeyHeaderName = "X-Token"
    service.apiKeyPrefix = "invalid\nprefix"
    let invalidPrefix = try #require(service.authorizationHeaderIssue)
    #expect(!invalidPrefix.contains(service.apiKeyPrefix))
    service.apiKeyPrefix = "Bearer "
    #expect(service.authorizationHeaderIssue == nil && service.setupIssue == nil)
    try service.validateAuthorizationHeader()
}

@Test func workflowRowWarningsMatchSelectionPreflightAndClearAfterEdits() throws {
    var flow = CustomWorkflow(name: "Fixture", endpointURL: "https://workflow.invalid",
                              customHeaders: [.init(), .init(name: "X-Example")])
    #expect(flow.customHeaders[0].setupIssue == nil)
    let missing = try #require(flow.customHeaders[1].setupIssue)
    #expect(flow.selectionSetupIssue == missing)
    let reference = CredentialReference(id: flow.customHeaders[1].id, endpoint: flow.endpointURL)
    flow.customHeaders[1].credential = reference
    #expect(flow.selectionSetupIssue == nil)
    flow.customHeaders[1].name = " Content-Length "
    let invalid = try #require(flow.customHeaders[1].setupIssue)
    #expect(invalid != missing && flow.selectionSetupIssue == invalid)
    flow.customHeaders[1].name = "X-Example"
    #expect(flow.customHeaders[1].setupIssue == nil && flow.selectionSetupIssue == nil)
    flow.endpointURL = "https://changed.invalid"
    #expect(flow.selectionSetupIssue == CredentialError.changedDestination.localizedDescription)
}

@Test func providerDefaultsAndAgentOverrideWarningsAreIndependent() throws {
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    let parent = AIModelParameterDefinition(key: "options", valueType: .integer)
    let child = AIModelParameterDefinition(key: "options.width", valueType: .integer)
    service.modelParameters = [parent, child]
    var agent = AIAgent.defaults[0]
    let issue = try #require(service.parameterIssue(for: nil))
    #expect(service.setupIssue(for: agent) == issue)
    let override = AgentServiceParameterOverride(parameterID: parent.id, isEnabled: false)
    agent.serviceBindings = [.init(serviceID: service.id, parameterOverrides: [override])]
    #expect(service.setupIssue(for: agent) == nil)
    #expect(service.parameterIssue(for: nil) == issue)
    service.modelParameters[0].defaultEnabled = false
    #expect(service.parameterIssue(for: nil) == nil)
    agent.serviceBindings[0].parameterOverrides[0].isEnabled = true
    #expect(service.setupIssue(for: agent) == issue)
    service.modelParameters[0].key = "options.height"
    #expect(service.setupIssue(for: agent) == nil && service.parameterIssue(for: nil) == nil)
}

@MainActor
@Test func onlyLegacyRowsShowPendingUntilMigrationIsVerified() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let id = UUID()
    let data = Data("""
    [{"endpointURL":"https://example.invalid","customHeaders":[
      {"id":"\(UUID())","name":"X-Legacy","value":"sample"},
      {"id":"\(id)","name":"X-Existing","value":"","credential":{"id":"\(id)","origin":"https://example.invalid:443"}}
    ]}]
    """.utf8)
    fixture.defaults.set(data, forKey: PreferenceKeys.customWorkflows)
    let manager = fixture.manager()
    let headers = try #require(manager.workflows.first?.customHeaders)
    let pending = try #require(headers.first?.credential)
    let existing = try #require(headers.last?.credential)
    #expect(manager.isPendingMigration(pending))
    #expect(!manager.isPendingMigration(existing) && !manager.isPendingMigration(nil))
    #expect(fixture.backend.accessCount == 0)

    fixture.backend.simulate(.ignoreWrite)
    await manager.migrateIfNeeded()
    #expect(manager.isPendingMigration(pending) && !manager.isPendingMigration(existing))
    #expect(fixture.defaults.data(forKey: PreferenceKeys.customWorkflows) == data)
    fixture.backend.simulate(.none)
    await manager.migrateIfNeeded()
    #expect(!manager.isPendingMigration(pending) && manager.canEdit)
}
