import Foundation
import Testing
@testable import OneclickAI

struct HistoryFixture {
    var calendar: Calendar
    let now: Date

    init(_ date: String = "2026-12-23T12:00:00Z", zone: String = "Europe/Amsterdam") {
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        now = ISO8601DateFormatter().date(from: date)!
    }

    func item(_ i: Int, at date: Date? = nil) -> HistoryRecord {
        .init(
            id: UUID(), createdAt: date ?? now.addingTimeInterval(-Double(i) * 6 * 3600),
            applicationName: "Editor", bundleIdentifier: "test.editor",
            agentName: ["翻译", "Polish", "总结", "Code"][i % 4], serviceName: "Mock",
            sourceText: "Source \(i)", outputText: "Result \(i)", detectedLanguage: "en",
            autoApplied: i.isMultiple(of: 3), notes: ""
        )
    }

    // The previous StatusBarMenu.trendPoints implementation, with the clock held
    // constant for repeatability. It recomputed filteredHistory inside each day.
    func originalPoints(_ items: [HistoryRecord], range: StatusMenuTrendRange, metric: StatusMenuTrendMetric) -> [Int] {
        func startDate() -> Date {
            let today = calendar.startOfDay(for: now)
            return calendar.date(byAdding: .day, value: -(range.dayCount - 1), to: today) ?? today
        }
        let startOfDay = calendar.startOfDay(for: startDate())
        return (0..<range.dayCount).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: startOfDay) else { return nil }
            let dayStart = calendar.startOfDay(for: date)
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
            let filtered = items.filter { $0.createdAt >= startDate() }
            let daily = filtered.filter { $0.createdAt >= dayStart && $0.createdAt < nextDay }
            switch metric {
            case .invocations: return daily.count
            case .autoApplied: return daily.filter(\.autoApplied).count
            case .activeAgents: return Set(daily.map(\.agentName)).count
            }
        }
    }
}

@Test(arguments: ["2026-03-30T12:00:00Z", "2026-10-26T12:00:00Z", "2026-01-01T12:00:00Z"])
func historyMatchesPreviousChartsAcrossDaylightSavingAndNewYear(date: String) {
    let fixture = HistoryFixture(date)
    let items = (0..<100).map { fixture.item($0) }.reversed()
    for range in StatusMenuTrendRange.allCases {
        let stats = HistoryStatistics(items: Array(items), range: range, now: fixture.now, calendar: fixture.calendar)
        #expect(stats.days.count == range.dayCount)
        for metric in StatusMenuTrendMetric.allCases {
            let reference = fixture.originalPoints(Array(items), range: range, metric: metric)
            #expect(stats.days.map { $0.counts[metric] } == reference)
        }
        #expect(stats.total[.activeAgents] == 4)
        #expect(stats.total.invocations == stats.days.reduce(0) { $0 + $1.counts.invocations })
    }
}

@Test(arguments: ["2027-01-01T12:00:00Z", "2026-03-30T12:00:00Z", "2026-10-26T12:00:00Z"])
func trendLabelsIncludeTodayAndMatchActualCalendarBuckets(date: String) {
    for zone in ["Asia/Shanghai", "Europe/Amsterdam", "America/Los_Angeles"] {
        let fixture = HistoryFixture(date, zone: zone)
        for range in StatusMenuTrendRange.allCases {
            let stats = HistoryStatistics(items: [], range: range, now: fixture.now, calendar: fixture.calendar)
            let offsets = range == .days7 ? Array(-6...0) : [-29, -23, -17, -12, -6, 0]
            let today = fixture.calendar.startOfDay(for: fixture.now)
            let expected = offsets.compactMap { fixture.calendar.date(byAdding: .day, value: $0, to: today) }
            #expect(stats.axisDates == expected)
            #expect(stats.axisDates.allSatisfy { date in stats.days.contains { $0.date == date } })
        }
    }
}

@Test func historyUsesExclusiveUpperBoundAndDistinctAgents() {
    let fixture = HistoryFixture()
    let today = fixture.calendar.startOfDay(for: fixture.now)
    let dates = [-7, -6, -1, 0, 1].map { fixture.calendar.date(byAdding: .day, value: $0, to: today)! }
    let stats = HistoryStatistics(
        items: dates.map { fixture.item(0, at: $0) },
        range: .days7, now: fixture.now, calendar: fixture.calendar
    )
    #expect(stats.days.map { $0.counts[.invocations] } == [1, 0, 0, 0, 0, 1, 1])
    #expect(stats.total.byAgent == ["翻译": 3])
    #expect(stats.total[.activeAgents] == 1)
    #expect(stats.total[.autoApplied] == 3)
}

@MainActor
@Test func historyCacheInvalidationLimitAndPrivacy() throws {
    let name = "test.history." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = UserDefaultsStore(defaults: defaults)
    let history = HistoryStore(store: store)
    #expect(!history.isRecording)
    let fixture = HistoryFixture()
    var constructed = false
    func makeRecord() -> HistoryRecord {
        constructed = true
        return fixture.item(0)
    }
    history.add(makeRecord())
    #expect(!constructed)
    history.isRecording = true
    func stats(_ date: Date, range: StatusMenuTrendRange = .days7) -> HistoryStatistics {
        history.statistics(for: range, now: date, calendar: fixture.calendar)
    }
    #expect(stats(fixture.now).total.invocations == 0)
    let items = (0...100).map { fixture.item($0) }
    store.saveCodable(Array(items.dropFirst()), forKey: PreferenceKeys.historyRecords)
    let full = HistoryStore(store: store)
    full.add(items[0])
    #expect(full.items.count == 100)
    #expect(full.items.last == items[99])
    #expect(HistoryStore(store: store).items == full.items)
    history.add(items[0])
    #expect(stats(fixture.now).total.invocations == 1)
    let later = fixture.now.addingTimeInterval(8 * 86400)
    #expect(stats(later).total.invocations == 0)
    #expect(stats(later, range: .days30).total.invocations == 1)
    history.isRecording = false
    history.add(items[1])
    #expect(history.items == [items[0]])
    #expect(HistoryStore(store: store).isRecording == false)
    history.delete(items[0])
    #expect(stats(fixture.now).total.invocations == 0)
    #expect(defaults.data(forKey: PreferenceKeys.historyRecords) == nil)
    history.isRecording = true
    history.add(items[2])
    history.clear()
    #expect(defaults.data(forKey: PreferenceKeys.historyRecords) == nil)
}
