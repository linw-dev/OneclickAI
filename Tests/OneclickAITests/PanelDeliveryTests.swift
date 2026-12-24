import AppKit
import Testing
@testable import OneclickAI

@MainActor
@Test func copiedFeedbackTracksOnlyTheCopiedCandidate() {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    let a = UUID(), b = UUID()
    panel.upsertServiceGroup(id: b, serviceName: "B", contentText: "draft", order: 1, isStreaming: true)
    panel.copyActiveResult()
    #expect(board.string(forType: .string) == "draft" && panel.copyTitle == tr("已复制"))

    panel.upsertServiceGroup(id: a, serviceName: "A", contentText: "", order: 0, isStreaming: true)
    #expect(panel.copyTitle == tr("已复制"))
    panel.upsertServiceGroup(id: b, serviceName: "B", contentText: "draft 2", order: 1, isStreaming: true)
    #expect(panel.copyTitle == tr("复制"))
    #expect(board.string(forType: .string) == "draft")
    panel.copyActiveResult()
    panel.upsertServiceGroup(id: a, serviceName: "A", contentText: "winner", order: 0, isPrimary: true)
    #expect(panel.activeResultText == "winner" && panel.copyTitle == tr("复制"))
    #expect(board.string(forType: .string) == "draft 2")
    panel.copyActiveResult()
    panel.upsertServiceGroup(id: b, serviceName: "B", contentText: "failed", order: 1, isError: true)
    #expect(panel.copyTitle == tr("已复制") && board.string(forType: .string) == "winner")
    panel.clearContent()
}

@MainActor
@Test func stoppingRetainsTheChosenProviderAndAnyExplicitlyKeptDrafts() {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    let first = UUID(), second = UUID()
    panel.upsertServiceGroup(id: first, serviceName: "Slow", providerName: "A",
                             contentText: "draft", order: 0, isStreaming: true)
    panel.upsertServiceGroup(id: second, serviceName: "Fast", providerName: "B",
                             contentText: "complete", order: 1, isPrimary: true)
    panel.keepPartialResult()
    #expect(panel.subtitle == "Fast" && panel.providerName == "B")
    #expect(panel.activeActionText == "complete" && panel.activeServiceGroup?.keptPartial == false)
    panel.adoptServiceGroup(id: first)
    #expect(panel.activeServiceGroup?.keptPartial == true)
    #expect(panel.serviceGroups.allSatisfy { !$0.isStreaming })
    var appended: String?
    panel.onSecondaryAction = { appended = $0 }
    panel.performSecondaryAction()
    panel.copyActiveResult()
    #expect(appended == "draft" && board.string(forType: .string) == "draft")
    panel.clearContent()
}
