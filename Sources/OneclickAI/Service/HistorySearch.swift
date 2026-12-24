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

        /// Until the new search finishes, older IDs cannot establish that the
        /// current text matches. An empty query needs no background work.
        func visibleRows(in items: [HistoryRecord], matching result: HistorySearch?) -> [HistoryRecord] {
            guard !text.isEmpty else { return items }
            guard let result, result.query == self else { return [] }
            return result.rows(in: items)
        }
    }

    let query: Query
    private let ids: Set<UUID>

    func rows(in items: [HistoryRecord]) -> [HistoryRecord] {
        items.filter { ids.contains($0.id) }
    }

    // A short history takes less time to search than a keystroke delay.
    // Stop estimating as soon as we know a longer search needs coalescing.
    static func typingDelay(for items: [HistoryRecord]) -> Duration? {
        var remaining = 128 * 1_024
        for item in items {
            remaining -= item.applicationName.utf8.count + item.bundleIdentifier.utf8.count
            remaining -= item.agentName.utf8.count + item.serviceName.utf8.count
            remaining -= item.sourceText.utf8.count + item.outputText.utf8.count + item.notes.utf8.count
            if remaining < 0 { return .milliseconds(75) }
        }
        return nil
    }

    // Leave the main actor for all potentially long string searches.
    #if compiler(>=6.2)
    @concurrent
    #endif
    static func find(_ query: Query, in items: [HistoryRecord], whileTyping: Bool = false) async throws -> Self {
        try Task.checkCancellation()
        if whileTyping, !query.text.isEmpty, let delay = typingDelay(for: items) {
            try await Task.sleep(for: delay)
        }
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
        notes.localizedCaseInsensitiveContains(query) ||
        sourceText.localizedCaseInsensitiveContains(query) ||
        outputText.localizedCaseInsensitiveContains(query)
    }

    /// Don't lay out complete documents to render a two-line sidebar excerpt.
    static func excerpt(_ text: String) -> String {
        let prefix = text.prefix(160)
        return String(prefix) + (prefix.endIndex == text.endIndex ? "" : "…")
    }
}
