import Foundation

/// Only explicit overrides belong in the table. In particular, a stored value
/// equal to today's global default still overrides a future default change.
struct ApplicationRuleSummary: Identifiable {
    struct Shortcut {
        let name: String
        /// Disabled global actions have no local key. An unrecorded local
        /// shortcut uses HotkeyManager's "Not recorded" label instead.
        let key: String?
        var workflow = false

        var label: String { key == nil ? tr("已停用全局「\(name)」") : name }
    }

    let application: KnownApplicationPreset
    var preferred: String?
    var shortcuts: [Shortcut] = []
    var selection: AutoSelectionMode?
    var completion: AIResultHandlingMode?

    var id: String { application.id }
    var hasRules: Bool {
        preferred != nil || !shortcuts.isEmpty || selection != nil || completion != nil
    }

    /// Index once, preserving the order of managed apps. Only read recorded
    /// shortcuts when the underlying data changes, not on every keystroke.
    @MainActor
    static func summaries(for applications: [KnownApplicationPreset], agents: [AIAgent], workflows: [CustomWorkflow],
                          keys: HotkeyManager, selection: AutoSelectionManager, results: ResultHandlingManager) -> [Self] {
        var rows = Dictionary(uniqueKeysWithValues: applications.map { ($0.id, Self(application: $0)) })
        let names = Dictionary(agents.map { ($0.id, $0.name.trimmingCharacters(in: .whitespacesAndNewlines)) },
                               uniquingKeysWith: { first, _ in first })
        let workflowNames = Dictionary(workflows.map { ($0.id, $0.resolvedName) }, uniquingKeysWith: { first, _ in first })
        func agentName(_ id: UUID) -> String {
            guard let name = names[id] else { return tr("找不到 Agent") }
            return name.isEmpty ? tr("未命名 Agent") : name
        }
        func workflowName(_ id: UUID) -> String {
            workflowNames[id] ?? tr("找不到工作流")
        }
        for item in keys.preferredAppAgentAssignments {
            rows[item.bundleIdentifier]?.preferred = agentName(item.agentID)
        }
        for item in keys.agentShortcutAssignments where !item.isGlobal {
            guard let id = item.bundleIdentifier else { continue }
            rows[id]?.shortcuts.append(Shortcut(name: agentName(item.agentID), key: keys.shortcutDescription(for: item)))
        }
        for item in keys.workflowShortcutAssignments where !item.isGlobal {
            guard let id = item.bundleIdentifier else { continue }
            rows[id]?.shortcuts.append(Shortcut(name: workflowName(item.workflowID),
                                                key: keys.shortcutDescription(for: item), workflow: true))
        }
        for item in keys.disabledGlobalAgentAssignments {
            rows[item.bundleIdentifier]?.shortcuts.append(Shortcut(name: agentName(item.agentID), key: nil))
        }
        for item in keys.disabledGlobalWorkflowAssignments {
            rows[item.bundleIdentifier]?.shortcuts.append(Shortcut(name: workflowName(item.workflowID), key: nil, workflow: true))
        }
        // Both managers use the first matching assignment when reading older preferences.
        for item in selection.assignments.reversed() { rows[item.bundleIdentifier]?.selection = item.mode }
        for item in results.assignments.reversed() { rows[item.bundleIdentifier]?.completion = item.mode }
        return applications.compactMap { rows[$0.id] }
    }

    func matches(_ query: String) -> Bool {
        if query.isEmpty { return true }
        let fields = [application.displayName, id, application.appPath, preferred,
                      selection?.displayName, completion?.displayName]
        if fields.contains(where: { $0?.localizedCaseInsensitiveContains(query) == true }) { return true }
        return shortcuts.contains {
            $0.label.localizedCaseInsensitiveContains(query) || $0.key?.localizedCaseInsensitiveContains(query) == true ||
                ($0.workflow && tr("工作流").localizedCaseInsensitiveContains(query))
        }
    }
}

struct ApplicationRuleGroups {
    let custom: [ApplicationRuleSummary]
    let inherited: [ApplicationRuleSummary]
    let filtering: Bool
    let expanded: Bool
    let visible: [ApplicationRuleSummary]

    init(_ rows: [ApplicationRuleSummary], search: String, showInherited: Bool?) {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = rows.filter { $0.matches(query) }
        custom = matches.filter(\.hasRules)
        inherited = matches.filter { !$0.hasRules }
        filtering = !query.isEmpty
        // Unconfigured apps are immediately discoverable in search and in a
        // fresh list. Clearing search restores the previous disclosure state.
        let initiallyExpanded = custom.isEmpty
        expanded = filtering || (showInherited ?? initiallyExpanded)
        visible = expanded ? custom + inherited : custom
    }

    func highlighted(_ id: String?, movingBy offset: Int = 0) -> ApplicationRuleSummary? {
        guard !visible.isEmpty else { return nil }
        let index = visible.firstIndex { $0.id == id } ?? 0
        return visible[min(max(index + offset, 0), visible.count - 1)]
    }
}
