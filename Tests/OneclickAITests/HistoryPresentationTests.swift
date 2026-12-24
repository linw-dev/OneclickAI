import Testing
@testable import OneclickAI

@Test func historyOnlyShowsMatchesForTheCurrentQueryAndRevision() async throws {
    var first = HistoryFixture().item(0)
    first.sourceText = "Wednesday"
    let second = HistoryFixture().item(1)
    let items = [first, second]
    let current = HistorySearch.Query(" Wednesday ", revision: 1)
    let matches = try await HistorySearch.find(current, in: items)
    #expect(current.visibleRows(in: items, matching: nil).isEmpty)
    #expect(current.visibleRows(in: items, matching: matches) == [first])

    let changed = HistorySearch.Query("Thursday", revision: 1)
    #expect(changed.visibleRows(in: items, matching: matches).isEmpty)
    first.sourceText = "Thursday"
    let revised = HistorySearch.Query("Wednesday", revision: 2)
    #expect(revised.visibleRows(in: [first, second], matching: matches).isEmpty)
    let cleared = HistorySearch.Query("  ", revision: 2)
    #expect(cleared.visibleRows(in: [second, first], matching: matches) == [second, first])
    #expect(cleared.visibleRows(in: [], matching: matches).isEmpty)
}
