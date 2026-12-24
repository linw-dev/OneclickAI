import Foundation
import Testing
@testable import OneclickAI

@Test func historySearchReturnsCompleteMatchesWithoutHoldingDeletedRows() async throws {
    let fixture = HistoryFixture()
    var items = (0..<100).map { fixture.item($0) }
    items[1].sourceText = String(repeating: "语句 🏔️ ", count: 10_000) + "Friday"
    items[3].outputText = "FRIDAY"
    items[5].bundleIdentifier = "app.Friday.demo"
    items[7].notes = "friday notes"
    let key = HistorySearch.Query("  friday\n", revision: 1)
    let result = try await HistorySearch.find(key, in: items)
    #expect(result.rows(in: items) == [items[1], items[3], items[5], items[7]])
    #expect(result.rows(in: [items[7]]) == [items[7]])
    #expect(result.rows(in: []).isEmpty)
    #expect(result.query != HistorySearch.Query("friday", revision: 2))
    let excerpt = HistoryRecord.excerpt(items[1].sourceText)
    #expect(excerpt.count <= 161 && excerpt.last == "…")
    #expect(!excerpt.contains("Friday"))
    #expect(HistoryRecord.excerpt("🌱") == "🌱")
}

@Test func historySearchKeepsOrderAndCooperatesWithCancellation() async throws {
    let fixture = HistoryFixture()
    let items = (0..<100).map { fixture.item($0) }
    for query in ["Editor", "翻译", "mock", "result 2", "SOURCE", "", "missing"] {
        let search = try await HistorySearch.find(.init(query, revision: 1), in: items)
        let reference = items.filter { item in
            query.isEmpty || [item.applicationName, item.bundleIdentifier, item.agentName, item.serviceName,
                              item.notes, item.sourceText, item.outputText].contains { $0.localizedCaseInsensitiveContains(query) }
        }
        #expect(search.rows(in: items) == reference)
    }
    let pending = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await HistorySearch.find(.init("late", revision: 1), in: items)
    }
    await #expect(throws: CancellationError.self) { try await pending.value }
}

@MainActor
@Test func unreadableHistoryIsNotOverwrittenOrSilentlyReenabled() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let damaged = Data("future history".utf8)
    fixture.defaults.set(damaged, forKey: PreferenceKeys.historyRecords)
    fixture.defaults.set(true, forKey: PreferenceKeys.recordHistory)
    let store = HistoryStore(store: fixture.store)
    let item = HistoryFixture().item(1)
    store.isRecording = true
    store.add(item)
    store.delete(item)
    #expect(store.isDamaged && !store.isRecording && store.items.isEmpty)
    #expect(fixture.defaults.data(forKey: PreferenceKeys.historyRecords) == damaged)
    store.clear()
    #expect(!store.isDamaged && !store.isRecording)
    #expect(fixture.defaults.object(forKey: PreferenceKeys.historyRecords) == nil)
    #expect(!HistoryStore(store: fixture.store).isRecording)
}

@MainActor
@Test func historyRevisionsChangeOnlyWhenRecordedItemsChange() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let store = HistoryStore(store: fixture.store)
    var item = HistoryFixture().item(0)
    let initial = store.revision
    store.add(item)
    #expect(store.revision == initial)
    store.isRecording = true
    store.add(item)
    let firstRevision = store.revision
    #expect(firstRevision > initial)
    item.sourceText = "new draft"
    store.add(item)
    #expect(store.items == [item])
    #expect(store.revision > firstRevision)
    let beforeClear = store.revision
    store.clear()
    #expect(store.revision > beforeClear)
}

@MainActor
@Test func nativeProviderMovesPersistAndRejectStaleOffsets() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    let ids = registry.services.map(\.id)
    registry.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)
    #expect(registry.services[2].id == ids.first)
    registry.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
    registry.move(fromOffsets: IndexSet(integer: ids.count + 1), toOffset: 0)
    registry.move(fromOffsets: IndexSet(integer: 0), toOffset: ids.count + 1)
    #expect(registry.services.map(\.id) == ids)
    #expect(registry.services.map(\.priority) == Array(ids.indices))
    #expect(fixture.registry().services == registry.services)
}

@MainActor
@Test func historyTypingDelayDependsOnSearchableBytesRatherThanRowCount() async throws {
    let fixture = HistoryFixture()
    let tiny = (0..<HistoryStore.capacity).map { fixture.item($0) }
    #expect(HistorySearch.typingDelay(for: tiny) == nil)
    var long = tiny[0]
    long.outputText = String(repeating: "🌱", count: 32_768)
    #expect(HistorySearch.typingDelay(for: [long]) == .milliseconds(75))
    long.outputText = String(repeating: "文", count: 25_000)
    #expect(HistorySearch.typingDelay(for: [long]) == nil)
    #expect(HistorySearch.typingDelay(for: [long, long]) == .milliseconds(75))
    long.notes = "Floating Panel Edit"
    let search = try await HistorySearch.find(.init("panel edit", revision: 1), in: [long], whileTyping: true)
    #expect(search.rows(in: [long]) == [long])
}

@MainActor
@Test func filteredHistoryImportsExactDraftsAndUndoSurvivesClearingHistory() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let history = HistoryStore(store: fixture.store)
    history.isRecording = true
    var record = HistoryFixture().item(0)
    record.sourceText = "  Cafe\u{301}\r\n" + String(repeating: "行", count: 600) + "  "
    record.outputText = "  Café\r\n" + String(repeating: "行", count: 600) + "  "
    history.add(record)
    history.add(HistoryFixture().item(1))
    let key = HistorySearch.Query("café", revision: history.revision)
    let matches = try await HistorySearch.find(key, in: history.items, whileTyping: true)
    let selected = try #require(matches.rows(in: history.items).first)
    let model = WorkbenchModel()
    model.openOffline(.drafts(original: "previous source", revision: "previous output"))
    model.openOffline(.drafts(original: selected.sourceText, revision: selected.outputText))
    history.clear()
    #expect(matches.rows(in: history.items).isEmpty)
    #expect(model.comparison.pair.original.utf8.elementsEqual(record.sourceText.utf8))
    #expect(model.comparison.pair.revision.utf8.elementsEqual(record.outputText.utf8))
    #expect(model.comparison.pair.status == .ready)
    model.comparison.undo()
    #expect(model.comparison.pair.original == "previous source")
    #expect(model.comparison.pair.revision == "previous output")
    #expect(history.items.isEmpty && !model.isRunning)
}
