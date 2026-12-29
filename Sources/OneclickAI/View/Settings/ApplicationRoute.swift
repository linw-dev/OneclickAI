import Foundation

extension KnownApplicationPreset {
    /// Identity for preferences only. No running process or selected text is needed.
    var routeTarget: FrontmostApplicationInfo {
        .init(displayName: displayName, bundleIdentifier: bundleIdentifier, processIdentifier: -1)
    }
}

/// Derive the inspector from the same ordered, deduplicated plan as execution.
/// Constructing a plan never runs a request or retrieves a Keychain credential.
struct ApplicationRoute {
    struct Target: Identifiable {
        let id: UUID
        let name: String
        let model: String
        let host: String?
        let issue: String?
        let overrideCount: Int

        init(service: AIServiceConfig, agent: AIAgent) {
            id = service.id
            name = service.displayName.isEmpty ? service.providerKind.rawValue : service.displayName
            model = service.model
            host = HTTPTransport.displayOrigin(service.endpointURLString).map { origin in
                origin.hasPrefix("https://") ? String(origin.dropFirst("https://".count)) : origin
            }
            issue = service.setupIssue(for: agent)
            let overrides = Set(agent.binding(for: service.id)?.parameterOverrides.map(\.id) ?? [])
            overrideCount = service.modelParameters.filter { overrides.contains($0.id) }.count
        }
    }

    let targets: [Target]
    let limit: Int
    let duplicateCount: Int
    var compares: Bool { limit > 1 }
    var firstUsable: Target? { targets.first { $0.issue == nil } }

    init(agent: AIAgent?, services: [AIServiceConfig], mode: AIResultHandlingMode,
         compare: Bool, maximumConcurrent: Int) {
        guard let agent else {
            targets = []
            limit = 0
            duplicateCount = 0
            return
        }
        let query = ProviderQuery(agent: agent, services: services, mode: mode, compare: compare,
                                  maximumConcurrent: maximumConcurrent)
        targets = query.services.map { Target(service: $0, agent: agent) }
        limit = query.limit
        duplicateCount = query.duplicateCount
    }
}
