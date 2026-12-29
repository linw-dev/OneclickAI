import Foundation
import Testing
@testable import OneclickAI

@Test func applicationRouteFollowsAgentAllowListAndNeverDisplaysPrivateURLs() throws {
    var service = AIServiceConfig.preset(kind: .openAI, priority: 1)
    service.isEnabled = true
    service.baseURL = "https://example.invalid:8443/private/secret?token=private"
    var excluded = AIServiceConfig.preset(kind: .deepSeek, priority: 0)
    excluded.isEnabled = true
    var agent = AIAgent.defaults[0]
    agent.useOnly([service.id], among: [service.id, excluded.id])
    let definition = try #require(service.modelParameters.first)
    agent.serviceBindings = [
        .init(serviceID: service.id, parameterOverrides: [
            .fromDefinition(definition),
            .init(parameterID: UUID(), isEnabled: true)
        ])
    ]
    let path = ApplicationRoute(agent: agent, services: [excluded, service], mode: .showFloatingPanel,
                                compare: true, maximumConcurrent: 2)
    #expect(path.targets.map(\.id) == [service.id])
    #expect(path.firstUsable?.host == "example.invalid:8443")
    #expect(path.firstUsable?.overrideCount == 1)
    #expect(!path.compares)
}

@Test func applicationRouteUsesRealFallbackOrderAndComparisonLimits() {
    var broken = AIServiceConfig.preset(kind: .openAI, priority: 0)
    broken.isEnabled = true
    broken.model = "gpt-4o-transcribe"
    var usable = AIServiceConfig.preset(kind: .openAI, priority: 1)
    usable.isEnabled = true
    var duplicate = usable
    duplicate.id = UUID()
    let providers = [broken, usable, duplicate]
    let preview = ApplicationRoute(agent: AIAgent.defaults[0], services: providers, mode: .showFloatingPanel,
                                   compare: true, maximumConcurrent: 4)
    #expect(preview.targets.map(\.id) == [broken.id, usable.id])
    #expect(preview.firstUsable?.id == usable.id)
    #expect(preview.targets.first?.issue != nil)
    #expect(preview.limit == 2)
    #expect(preview.duplicateCount == 1)
    let write = ApplicationRoute(agent: AIAgent.defaults[0], services: providers, mode: .replaceSelection,
                                 compare: true, maximumConcurrent: 4)
    #expect(!write.compares)
    #expect(write.limit == 1)
    let missing = ApplicationRoute(agent: nil, services: providers, mode: .showFloatingPanel,
                                   compare: true, maximumConcurrent: 4)
    #expect(missing.targets.isEmpty)
}
