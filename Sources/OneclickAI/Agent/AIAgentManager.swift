import Foundation
import SwiftUI

@MainActor
final class AIAgentManager: ObservableObject {
    static let shared = AIAgentManager()

    static let commonApplications = ApplicationCatalog.commonApplications

    @Published var agents: [AIAgent] {
        didSet { persistAgents() }
    }

    private let store: UserDefaultsStore

    init(store: UserDefaultsStore = .shared) {
        self.store = store
        let loadedAgents = store.loadCodable([AIAgent].self, forKey: PreferenceKeys.agents, default: AIAgent.defaults)
        let migratedAgents = Self.migrateAgents(loadedAgents)
        self.agents = migratedAgents
        store.removeValue(for: "oneclickai.appAssignments")

        if agents.isEmpty {
            agents = AIAgent.defaults
        }
        if migratedAgents != loadedAgents {
            persistAgents()
        }
    }

    func persistAgents() {
        store.saveCodable(agents, forKey: PreferenceKeys.agents)
    }

    func upsert(_ agent: AIAgent) {
        if let index = agents.firstIndex(where: { $0.id == agent.id }) {
            agents[index] = agent
        } else {
            agents.append(agent)
        }
    }

    func delete(_ agent: AIAgent) {
        guard agents.count > 1 else { return }
        agents.removeAll { $0.id == agent.id }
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
                let enabledServiceIDs = Set(AIServiceRegistry.shared.enabledServices.map(\.id))
                let explicitlySelectedServiceIDs = Set(migrated.serviceBindings.map(\.serviceID))
                migrated.excludedServiceIDs = Array(enabledServiceIDs.subtracting(explicitlySelectedServiceIDs)).sorted {
                    $0.uuidString < $1.uuidString
                }
            }

            migrated.usesLegacyServiceBindingSelectionModel = false
            return migrated
        }
    }
}
