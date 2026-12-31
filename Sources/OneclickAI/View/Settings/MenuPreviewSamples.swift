import Foundation

/// Local values only. No registry, user actions, or history store is consulted.
/// Only the display catalog survives construction, not a runnable service.
enum MenuPreviewSamples {
    static let catalog: StatusCommandCatalog = {
        var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
        service.baseURL = "https://example.invalid/v1"
        service.isEnabled = true
        let agents = AIAgent.defaults.map { original in
            var agent = original
            switch agent.id {
            case AIAgent.polishID: agent.outputMode = .replaceSelection
            case AIAgent.codeExplainID: agent.outputMode = .appendAfterSelection
            default: agent.outputMode = .showFloatingPanel
            }
            return agent
        }
        var workflow = CustomWorkflow(name: tr("查询工单"), endpointURL: "https://example.invalid/ticket")
        workflow.outputMode = .showFloatingPanel
        return StatusCommandCatalog(agents: agents, services: [service], workflows: [workflow])
    }()

    // The 7-day and 30-day charts share exactly the same recent activity.
    private static let dailyCounts = [
        6, 4, 7, 3, 5, 9, 2, 4, 7, 9, 4, 3, 5, 8, 4,
        3, 6, 7, 5, 2, 8, 6, 3, 5, 8, 4, 10, 6, 12, 9
    ]
    static let historyCount = dailyCounts.reduce(0, +)

    static func statistics(for range: StatusMenuTrendRange, now: Date = Date(),
                           calendar: Calendar = .current) -> HistoryStatistics {
        let names = AIAgent.defaults.map(\.name)
        var samples: [HistoryRecord] = []
        for (offset, count) in dailyCounts.reversed().prefix(range.dayCount).enumerated() {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            let distinct = min(names.count, 2 + offset % 3)
            for index in 0..<count {
                let agent = names[(index + offset) % distinct]
                samples.append(HistoryRecord(
                    id: UUID(), createdAt: day, applicationName: "TextEdit", bundleIdentifier: "",
                    agentName: agent, serviceName: "", sourceText: "", outputText: "",
                    detectedLanguage: "", autoApplied: (index + offset) % 3 == 0, notes: ""
                ))
            }
        }
        return HistoryStatistics(items: samples, range: range, now: now, calendar: calendar)
    }
}
