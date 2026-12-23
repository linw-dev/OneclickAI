import Foundation

/// Keep just IDs in the view. Deleting or clearing history immediately removes
/// the corresponding rows, even while a query over an older snapshot is pending.
struct HistorySearch: Sendable {
    struct Query: Hashable, Sendable {
        let text: String
        let revision: UInt64

        init(_ text: String, revision: UInt64) {
            self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            self.revision = revision
        }
    }

    let query: Query
    private let ids: Set<UUID>

    func rows(in items: [HistoryRecord]) -> [HistoryRecord] {
        items.filter { ids.contains($0.id) }
    }

    // Leave the main actor for all potentially long string searches.
    #if compiler(>=6.2)
    @concurrent
    #endif
    static func find(_ query: Query, in items: [HistoryRecord]) async throws -> Self {
        var ids = Set<UUID>()
        for item in items {
            try Task.checkCancellation()
            if query.text.isEmpty || item.matches(query.text) { ids.insert(item.id) }
        }
        try Task.checkCancellation()
        return Self(query: query, ids: ids)
    }
}

extension HistoryRecord {
    func matches(_ query: String) -> Bool {
        applicationName.localizedCaseInsensitiveContains(query) ||
        agentName.localizedCaseInsensitiveContains(query) ||
        serviceName.localizedCaseInsensitiveContains(query) ||
        bundleIdentifier.localizedCaseInsensitiveContains(query) ||
        sourceText.localizedCaseInsensitiveContains(query) ||
        outputText.localizedCaseInsensitiveContains(query) ||
        notes.localizedCaseInsensitiveContains(query)
    }

    /// Don't lay out complete documents to render a two-line sidebar excerpt.
    static func excerpt(_ text: String) -> String {
        let prefix = text.prefix(160)
        return String(prefix) + (prefix.endIndex == text.endIndex ? "" : "…")
    }
}
