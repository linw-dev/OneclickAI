import Foundation
import SwiftUI

@MainActor
final class AIAgentManager: ObservableObject {
    static let shared = AIAgentManager()

    static let commonApplications = ApplicationCatalog.commonApplications

    @Published private(set) var agents: [AIAgent] = []
    @Published private(set) var isDamaged = false
    private let store: UserDefaultsStore

    init(store: UserDefaultsStore = .shared) {
        self.store = store
        loadAgents()
    }

    /// Only a new installation may start with the built-in defaults. Loading
    /// them for unreadable data could route an existing shortcut to providers
    /// that were explicitly excluded by the user.
    private func loadAgents() {
        do {
            let saved = try store.readConfiguration([AIAgent].self, forKey: PreferenceKeys.agents)
            let loaded = saved ?? AIAgent.defaults
            guard !loaded.isEmpty, Set(loaded.map(\.id)).count == loaded.count else {
                throw CredentialError.damagedPreferences
            }
            let migrated = Self.migrateAgents(loaded)
            agents = migrated
            isDamaged = false
            if saved != nil && migrated != loaded { persistAgents() }
        } catch {
            agents = []
            isDamaged = true
        }
    }

    func retryLoading() {
        guard isDamaged else { return }
        loadAgents()
    }

    private func persistAgents() {
        guard !isDamaged, !agents.isEmpty else { return }
        store.saveCodable(agents, forKey: PreferenceKeys.agents)
    }

    func update(_ agent: AIAgent) {
        guard !isDamaged, let index = agents.firstIndex(where: { $0.id == agent.id }),
              agents[index] != agent else { return }
        agents[index] = agent
        persistAgents()
    }

    func upsert(_ agent: AIAgent) {
        guard !isDamaged else { return }
        if agents.contains(where: { $0.id == agent.id }) {
            update(agent)
        } else {
            agents.append(agent)
            persistAgents()
        }
    }

    func delete(_ agent: AIAgent) {
        guard !isDamaged, agents.count > 1, let index = agents.firstIndex(where: { $0.id == agent.id }) else { return }
        agents.remove(at: index)
        persistAgents()
        HotkeyManager.shared.removeAgentShortcuts(forAgentID: agent.id)
    }

    func agent(for application: FrontmostApplicationInfo) -> AIAgent? {
        agent(for: application, preferredAgentID: nil)
    }

    func agent(for application: FrontmostApplicationInfo, preferredAgentID: UUID?) -> AIAgent? {
        guard let resolvedAssignment = HotkeyManager.shared.effectiveAssignment(
            for: application,
            preferredAgentID: preferredAgentID
        ) else {
            return nil
        }
        return agents.first(where: { $0.id == resolvedAssignment.agentID })
    }

    private static func migrateAgents(_ agents: [AIAgent]) -> [AIAgent] {
        agents.map { agent in
            var migrated = agent
            migrated.iconText = AIAgent.sanitizedIconText(migrated.iconText)
            if migrated.iconText.isEmpty, let suggested = AIAgent.suggestedIconText(for: migrated.id) {
                migrated.iconText = suggested
            }
            var seenServiceIDs = Set<UUID>()
            migrated.serviceBindings = migrated.serviceBindings.filter { binding in
                seenServiceIDs.insert(binding.serviceID).inserted
            }
            var seenExcludedServiceIDs = Set<UUID>()
            migrated.excludedServiceIDs = migrated.excludedServiceIDs.filter { serviceID in
                seenExcludedServiceIDs.insert(serviceID).inserted
            }

            if migrated.usesLegacyServiceBindingSelectionModel {
                migrated.useOnly(migrated.serviceBindings.map(\.serviceID), among: AIServiceRegistry.shared.services.map(\.id))
            }

            migrated.usesLegacyServiceBindingSelectionModel = false
            return migrated
        }
    }
}
