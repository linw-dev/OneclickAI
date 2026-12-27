import Foundation

/// One snapshot for the chart, totals, and ranking. It never retains the source or result text.
struct HistoryStatistics: Equatable {
    struct Counts: Equatable {
        private(set) var invocations = 0
        private(set) var autoApplied = 0
        private(set) var byAgent: [String: Int] = [:]

        mutating func include(_ item: HistoryRecord) {
            invocations += 1
            if item.autoApplied { autoApplied += 1 }
            byAgent[item.agentName, default: 0] += 1
        }

        subscript(_ metric: StatusMenuTrendMetric) -> Int {
            switch metric {
            case .invocations: invocations
            case .autoApplied: autoApplied
            case .activeAgents: byAgent.count
            }
        }
    }

    struct Day: Identifiable, Equatable {
        let date: Date
        var counts = Counts()
        var id: Date { date }
    }

    private(set) var days: [Day]
    private(set) var total = Counts()

    // Use actual bucket starts, including today. A week fits every date.
    // For a month, round five evenly spaced intervals to complete days.
    var axisDates: [Date] {
        guard days.count > 7 else { return days.map(\.date) }
        let intervals = 5
        return (0...intervals).map { tick in
            let index = (tick * (days.count - 1) + intervals / 2) / intervals
            return days[index].date
        }
    }

    init(items: [HistoryRecord], range: StatusMenuTrendRange, now: Date, calendar: Calendar) {
        days = []
        guard let today = calendar.dateInterval(of: .day, for: now) else { return }
        // A local midnight can be skipped or repeated. Step just inside
        // the preceding day, then ask for its earliest valid instant.
        days.reserveCapacity(range.dayCount)
        var start = today.start
        days.append(Day(date: start))
        for _ in 1..<range.dayCount {
            start = calendar.startOfDay(for: start.addingTimeInterval(-1))
            days.append(Day(date: start))
        }
        days.reverse()

        for item in items where item.createdAt >= start && item.createdAt < today.end {
            // Locate the half-open day interval without doing calendar math per record.
            var lower = 0
            var upper = days.count
            while upper - lower > 1 {
                let mid = (lower + upper) / 2
                if item.createdAt < days[mid].date {
                    upper = mid
                } else {
                    lower = mid
                }
            }
            days[lower].counts.include(item)
            total.include(item)
        }
    }
}
