import Foundation
import Testing
@testable import OneclickAI

@MainActor
@Test func pendingPanelRequestsRequireTheSameOpenResultAndProvider() async {
    let panel = ResultPanelState()
    let a = ResultPanelServiceGroup(serviceName: "A", contentText: "First", isPrimary: true)
    let b = ResultPanelServiceGroup(serviceName: "B", contentText: "Second")
    let model = ResultPanelModel(
        title: "Example", subtitle: "A", text: a.contentText, statusText: "Ready", statusSymbol: "sparkles",
        primaryActionTitle: "Replace", secondaryActionTitle: nil, onSecondaryAction: nil,
        onClose: {}, serviceGroups: [a, b]
    )
    var calls = 0
    panel.apply(snapshot: model)
    let closed = panel.enqueueRequest { calls += 1 }
    panel.clearContent()
    await closed.value
    panel.apply(snapshot: model)
    let replaced = panel.enqueueRequest { calls += 1 }
    panel.apply(snapshot: model)
    await replaced.value
    let switched = panel.enqueueRequest { calls += 1 }
    panel.adoptServiceGroup(id: b.id)
    await switched.value
    // Returning to the same answer cannot revive a queued request or write.
    let prior = panel.writeTarget
    let roundTrip = panel.enqueueRequest { calls += 1 }
    panel.adoptServiceGroup(id: a.id)
    panel.adoptServiceGroup(id: b.id)
    await roundTrip.value
    #expect(panel.writeTarget != prior)
    #expect(panel.activeActionText == b.contentText)
    let cancelled = panel.enqueueRequest { calls += 1 }
    cancelled.cancel()
    await cancelled.value
    #expect(calls == 0)

    await panel.enqueueRequest { calls += 1 }.value
    #expect(calls == 1)
    panel.clearContent()
}

@MainActor
@Test func returningToAnAnswerRetiresItsOldMenuAndButtons() {
    let panel = ResultPanelState()
    let a = ResultPanelServiceGroup(serviceName: "A", contentText: "First", isPrimary: true)
    let b = ResultPanelServiceGroup(serviceName: "B", contentText: "Second")
    let current = UUID(), next = UUID()
    var writes = [String](), agents = [UUID]()
    panel.apply(snapshot: .init(
        title: "Example", subtitle: "A",
        agentOptions: [.init(id: current, name: "Translate"), .init(id: next, name: "Shorten")],
        selectedAgentID: current, text: a.contentText, statusText: "Ready", statusSymbol: "sparkles",
        onAgentSelected: { agents.append($0) }, primaryActionTitle: "Replace",
        onPrimaryAction: { writes.append($0) }, secondaryActionTitle: nil, onSecondaryAction: nil,
        onClose: {}, serviceGroups: [a, b]))
    let menu = panel.snapshotID
    let replace = panel.command(.primary)
    panel.adoptServiceGroup(id: b.id)
    panel.adoptServiceGroup(id: a.id)
    panel.runAgent(next, from: menu)
    replace()
    #expect(writes.isEmpty && agents.isEmpty)

    let latestMenu = panel.snapshotID
    let latestReplace = panel.command(.primary)
    panel.adoptServiceGroup(id: a.id)
    panel.runAgent(next, from: latestMenu)
    latestReplace()
    #expect(writes == [a.contentText] && agents == [next])
    panel.clearContent()
}
