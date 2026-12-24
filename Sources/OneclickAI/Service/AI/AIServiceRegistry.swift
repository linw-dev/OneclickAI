import Foundation
import SwiftUI

@MainActor
final class AIServiceRegistry: SecureConfigurations<AIServiceConfig> {
    static let shared = AIServiceRegistry()

    var services: [AIServiceConfig] { items }
    var enabledServices: [AIServiceConfig] { blockingIssue == nil ? services.filter(\.isEnabled) : [] }

    init(store: UserDefaultsStore = .shared, vault: CredentialVault = .shared) {
        super.init(
            store: store, key: PreferenceKeys.serviceConfigs, vault: vault,
            category: .providers, defaults: Self.presets(),
            prepare: { Self.ordered($0.sorted { $0.priority < $1.priority }) }
        )
    }

    private static func presets() -> [AIServiceConfig] {
        AIProviderKind.allCases.enumerated().map { index, kind in
            kind == .cliProxyAPI ? CLIProxyService.preset(priority: index) : .preset(kind: kind, priority: index)
        }
    }

    private static func ordered(_ services: [AIServiceConfig]) -> [AIServiceConfig] {
        var updated = services
        for i in updated.indices where updated[i].priority != i { updated[i].priority = i }
        return updated
    }

    /// An unreadable archive also presents an empty provider list. Opening
    /// Agent settings must not treat that as the user deleting every provider.
    func reconciledBindings(
        _ bindings: [AgentServiceBinding],
        normalize: (AgentServiceBinding, AIServiceConfig) -> AgentServiceBinding
    ) -> [AgentServiceBinding] {
        guard blockingIssue == nil else { return bindings }
        let byID = Dictionary(uniqueKeysWithValues: services.map { ($0.id, $0) })
        var seen = Set<UUID>()
        return bindings.compactMap { binding in
            guard let service = byID[binding.serviceID], seen.insert(binding.serviceID).inserted else { return nil }
            return normalize(binding, service)
        }
    }

    func update(_ service: AIServiceConfig) {
        edit { services in
            guard let i = services.firstIndex(where: { $0.id == service.id }) else { return }
            services[i] = service
        }
    }

    @discardableResult
    func addCustomService() -> AIServiceConfig {
        let index = services.firstIndex(where: { !$0.isEnabled }) ?? services.endIndex
        var service = AIServiceConfig.preset(kind: .openAI, priority: index)
        service.displayName = "Custom Compatible API"
        service.baseURL = ""
        service.model = "gpt-4.1-mini"
        edit { services in
            services.insert(service, at: index)
            services = Self.ordered(services)
        }
        return service
    }

    func setEnabled(_ isEnabled: Bool, for serviceID: UUID) {
        edit { services in
            guard let i = services.firstIndex(where: { $0.id == serviceID }),
                  services[i].isEnabled != isEnabled else { return }
            var updated = services.remove(at: i)
            updated.isEnabled = isEnabled
            services.insert(updated, at: services.firstIndex(where: { !$0.isEnabled }) ?? services.endIndex)
            services = Self.ordered(services)
        }
    }

    /// Native List moves arrive only after a successful drop.
    func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        guard !offsets.isEmpty, offsets.allSatisfy(services.indices.contains),
              (0...services.count).contains(destination) else { return }
        edit { services in
            services.move(fromOffsets: offsets, toOffset: destination)
            services = Self.ordered(services)
        }
    }

    func move(draggedServiceID: UUID, to targetServiceID: UUID) {
        edit { services in
            guard let source = services.firstIndex(where: { $0.id == draggedServiceID }),
                  let target = services.firstIndex(where: { $0.id == targetServiceID }),
                  source != target else { return }
            let service = services.remove(at: source)
            services.insert(service, at: target)
            services = Self.ordered(services)
        }
    }

    func setAPIKey(_ value: String?, for id: UUID) async throws -> Bool {
        var updated = services
        guard let i = updated.firstIndex(where: { $0.id == id }) else { return false }
        var saving: [CredentialReference: String] = [:]
        if let value {
            let service = updated[i]
            let endpoint = service.endpointURLString
            _ = try HTTPTransport.endpoint(endpoint)
            try HTTPTransport.validateHeader(name: service.apiKeyHeaderName, value: service.apiKeyPrefix + value)
            let reference = CredentialReference(id: id, endpoint: endpoint)
            saving[reference] = value
            updated[i].credential = reference
        } else {
            updated[i].credential = nil
        }
        return await changeCredentials(to: updated, saving: saving)
    }

    @discardableResult
    func delete(_ service: AIServiceConfig) async -> Bool {
        await changeCredentials(to: Self.ordered(services.filter { $0.id != service.id }))
    }

    @discardableResult
    func resetToDefaults() async -> Bool {
        await changeCredentials(to: Self.presets())
    }
}
