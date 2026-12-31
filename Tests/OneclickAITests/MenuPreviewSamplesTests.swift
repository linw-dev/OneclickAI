import Foundation
import Testing
@testable import OneclickAI

@Test func menuPreviewListsAIAndHTTPActionsWithTheirOutputModes() throws {
    let catalog = MenuPreviewSamples.catalog
    let actions = catalog.visibleActions
    #expect(actions.filter(\.isAgent).map(\.id) == AIAgent.defaults.map { StatusCommand.ID.agent($0.id) })
    #expect(actions.first { $0.id == .agent(AIAgent.polishID) }?.outputMode == .replaceSelection)
    #expect(actions.first { $0.id == .agent(AIAgent.codeExplainID) }?.outputMode == .appendAfterSelection)
    let workflow = try #require(actions.first(where: { !$0.isAgent }))
    #expect(workflow.outputMode == .showFloatingPanel)
    #expect(actions.first?.id == .agent(AIAgent.translateID))
    #expect(actions.last == workflow)
    #expect(catalog.matching("http").first == workflow)
}

@Test func menuPreviewTrendsAgreeAcrossRangesAndMetrics() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Amsterdam"))
    let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 31, hour: 8)))
    let month = MenuPreviewSamples.statistics(for: .days30, now: now, calendar: calendar)
    let week = MenuPreviewSamples.statistics(for: .days7, now: now, calendar: calendar)
    #expect(month.days.count == 30)
    #expect(week.days.count == 7)
    #expect(Array(month.days.suffix(7)) == week.days)
    #expect(month.total.invocations == MenuPreviewSamples.historyCount)
    #expect(week.total.byAgent.count == AIAgent.defaults.count)
    #expect(week.total.autoApplied < week.total.invocations)
    for metric in StatusMenuTrendMetric.allCases {
        let values = week.days.map { $0.counts[metric] }
        #expect(Set(values).count > 1)
    }
}

@MainActor
@Test func compactMenuKeepsTheFullCatalogInAShorterScrollView() {
    let catalog = MenuPreviewSamples.catalog
    let regular = StatusSearchView.size(for: catalog)
    let compact = StatusSearchView.size(for: catalog, maximumRows: 3)
    #expect(compact.width == regular.width)
    #expect(compact.height < regular.height)
    #expect(catalog.visibleActions.count > 3)
}
