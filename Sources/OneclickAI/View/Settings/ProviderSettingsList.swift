import Foundation

/// The registry can contain interleaved rows from earlier versions. Keep each
/// section in priority order and use the same visual order for keyboard travel.
struct ProviderSettingsList {
    let enabled: [AIServiceConfig]
    let disabled: [AIServiceConfig]
    let services: [AIServiceConfig]
    let isFiltering: Bool

    init(_ providers: [AIServiceConfig], search: String) {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        isFiltering = !query.isEmpty
        let matches = query.isEmpty ? providers : providers.filter { service in
            service.displayName.localizedCaseInsensitiveContains(query) ||
            service.providerKind.rawValue.localizedCaseInsensitiveContains(query) ||
            service.providerKind.searchAliases.localizedCaseInsensitiveContains(query) ||
            service.model.localizedCaseInsensitiveContains(query) ||
            service.baseURL.localizedCaseInsensitiveContains(query)
        }
        enabled = matches.filter(\.isEnabled)
        disabled = matches.filter { !$0.isEnabled }
        services = enabled + disabled
    }

    func highlightedID(_ id: UUID?, movingBy offset: Int = 0) -> UUID? {
        guard !services.isEmpty else { return nil }
        let index = services.firstIndex(where: { $0.id == id }) ?? 0
        return services[min(max(index + offset, 0), services.count - 1)].id
    }

    static func name(of service: AIServiceConfig) -> String {
        let trimmed = service.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? service.providerKind.rawValue : trimmed
    }
}
