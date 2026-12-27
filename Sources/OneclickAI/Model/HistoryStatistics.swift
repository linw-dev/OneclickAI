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
        let today = calendar.startOfDay(for: now)
        // Calendar days can be 23 or 25 hours long across daylight-saving transitions.
        let boundaries = ((1 - range.dayCount)...1).compactMap {
            calendar.date(byAdding: .day, value: $0, to: today)
        }
        days = boundaries.dropLast().map { Day(date: $0) }
        guard let start = boundaries.first, let end = boundaries.last else { return }

        for item in items where item.createdAt >= start && item.createdAt < end {
            // Locate the half-open day interval without doing calendar math per record.
            var lower = 0
            var upper = days.count
            while upper - lower > 1 {
                let mid = (lower + upper) / 2
                if item.createdAt < boundaries[mid] {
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
