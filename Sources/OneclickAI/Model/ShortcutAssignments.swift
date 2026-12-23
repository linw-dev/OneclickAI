import Foundation

enum ExecutionTriggerTarget: Hashable, Sendable {
    case agent(UUID)
    case workflow(UUID)

    var id: UUID {
        switch self {
        case .agent(let id), .workflow(let id):
            return id
        }
    }
}

struct AppAutoSelectionAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var mode: AutoSelectionMode

    init(applicationName: String, bundleIdentifier: String, mode: AutoSelectionMode) {
        self.id = bundleIdentifier
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.mode = mode
    }
}

struct AppShortcutAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var mode: ShortcutMode

    init(applicationName: String, bundleIdentifier: String, mode: ShortcutMode) {
        self.id = bundleIdentifier
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.mode = mode
    }
}

struct AppDisabledGlobalAgentAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var agentID: UUID

    init(applicationName: String, bundleIdentifier: String, agentID: UUID) {
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.agentID = agentID
        self.id = "\(bundleIdentifier)::\(agentID.uuidString)"
    }
}

struct AppPreferredAgentAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var agentID: UUID

    init(applicationName: String, bundleIdentifier: String, agentID: UUID) {
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.agentID = agentID
        self.id = bundleIdentifier
    }
}

struct AgentShortcutAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var applicationName: String?
    var bundleIdentifier: String?
    var agentID: UUID
    var mode: ShortcutMode

    private enum CodingKeys: String, CodingKey {
        case id
        case applicationName
        case bundleIdentifier
        case agentID
        case mode
    }

    init(
        id: UUID = UUID(),
        applicationName: String? = nil,
        bundleIdentifier: String? = nil,
        agentID: UUID,
        mode: ShortcutMode = .keyboardShortcut
    ) {
        self.id = id
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.agentID = agentID
        self.mode = mode
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        applicationName = try container.decodeIfPresent(String.self, forKey: .applicationName)
        bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        agentID = try container.decode(UUID.self, forKey: .agentID)
        mode = try container.decodeIfPresent(ShortcutMode.self, forKey: .mode) ?? .keyboardShortcut
    }

    var isGlobal: Bool {
        (bundleIdentifier?.isEmpty ?? true)
    }
}

struct WorkflowShortcutAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var applicationName: String?
    var bundleIdentifier: String?
    var workflowID: UUID
    var mode: ShortcutMode

    init(
        id: UUID = UUID(),
        applicationName: String? = nil,
        bundleIdentifier: String? = nil,
        workflowID: UUID,
        mode: ShortcutMode = .keyboardShortcut
    ) {
        self.id = id
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.workflowID = workflowID
        self.mode = mode
    }

    var isGlobal: Bool {
        (bundleIdentifier?.isEmpty ?? true)
    }
}

struct AppDisabledGlobalWorkflowAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var workflowID: UUID

    init(applicationName: String, bundleIdentifier: String, workflowID: UUID) {
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.workflowID = workflowID
        self.id = "\(bundleIdentifier)::\(workflowID.uuidString)"
    }
}

struct AppResultHandlingAssignment: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var applicationName: String
    var bundleIdentifier: String
    var mode: AIResultHandlingMode

    init(applicationName: String, bundleIdentifier: String, mode: AIResultHandlingMode) {
        self.id = bundleIdentifier
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
        self.mode = mode
    }
}
