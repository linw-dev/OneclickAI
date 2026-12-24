import ApplicationServices
import Testing
@testable import OneclickAI

@Test func accessibilityErrorsAfterDispatchRemainUnconfirmed() {
    #expect(WriteBackOutcome.direct(.success) == .confirmed)
    #expect(WriteBackOutcome.direct(.cannotComplete) == .unconfirmed)
    #expect(WriteBackOutcome.direct(.failure) == .unconfirmed)
}

@Test func pasteRequiresDispatchRestorationAndExactReadBack() {
    let expected = "Café"
    for dispatch in [PasteDispatch.notPosted, .posted(clipboardRestored: false)] {
        var reads = 0
        let outcome = WriteBackOutcome.paste(dispatch, expected: expected) {
            reads += 1
            return expected
        }
        #expect(reads == 0)
        #expect(outcome == (dispatch == .notPosted ? .notSent : .unconfirmed))
    }

    let posted = PasteDispatch.posted(clipboardRestored: true)
    for actual in [nil, "other", "Cafe\u{301}"] as [String?] {
        let outcome = WriteBackOutcome.paste(posted, expected: expected) { actual }
        #expect(outcome == .unconfirmed)
    }
    let confirmed = WriteBackOutcome.paste(posted, expected: expected) { expected }
    #expect(confirmed == .confirmed)
}

@MainActor
@Test func writeStatusSurvivesFieldChangesButNeverCrossesRequests() {
    let panel = ResultPanelState()
    var model = ResultPanelModel(
        title: "Review", subtitle: "Workflow", text: "Summary", actionText: "Detail",
        statusText: "Preview", statusSymbol: "sparkles", writeBackOutcome: .unconfirmed,
        primaryActionTitle: "Replace", secondaryActionTitle: nil, onSecondaryAction: nil, onClose: {}
    )
    panel.apply(snapshot: model)
    #expect(panel.writeBackOutcome == .unconfirmed && panel.extraWriteBackHeight > 0)
    panel.preview(.writeBack)
    let feedback = panel.reportWriteBack(.notSent)
    #expect(feedback == .unconfirmed && panel.writeBackOutcome == feedback)
    #expect(panel.writeBackOutcome == .unconfirmed && panel.activeResultText == "Detail")
    panel.reportWriteBack(.confirmed)
    panel.preview(.display)
    #expect(panel.writeBackOutcome == .confirmed && panel.activeResultText == "Summary")
    panel.reportWriteBack(.notSent)
    #expect(panel.writeBackOutcome == .notSent)

    model.actionText = nil
    model.writeBackOutcome = nil
    model.inlinePromptPlaceholder = "Continue"
    model.onInlinePromptSubmit = { _, _ in }
    panel.apply(snapshot: model)
    #expect(panel.writeBackOutcome == nil && panel.extraWriteBackHeight == 0)
    let initialHeight = panel.minPanelHeight
    panel.reportWriteBack(.unconfirmed)
    #expect(panel.showsInlinePromptEditor && panel.minPanelHeight > initialHeight)
    panel.configureLoading(title: "", subtitle: "", summaryText: "", statusText: "",
                           isPinned: false, actionLayout: .bottomBar, preferredWidth: 460, maxPanelHeight: 540)
    panel.reportWriteBack(.confirmed)
    #expect(panel.writeBackOutcome == nil && panel.extraWriteBackHeight == 0)
    panel.apply(snapshot: model)
    panel.reportWriteBack(.confirmed)
    panel.clearContent()
    #expect(panel.writeBackOutcome == nil)
}

@MainActor
@Test func writeTargetFollowsAdoptionButSurvivesKeepingTheCurrentStream() {
    let panel = ResultPanelState()
    let a = ResultPanelServiceGroup(serviceName: "A", contentText: "First", isPrimary: true)
    let b = ResultPanelServiceGroup(serviceName: "B", contentText: "Second")
    panel.upsertServiceGroup(id: a.id, serviceName: a.serviceName, contentText: a.contentText,
                             order: 0, isPrimary: true, isStreaming: true)
    panel.upsertServiceGroup(id: b.id, serviceName: b.serviceName, contentText: b.contentText,
                             order: 1, isStreaming: true)
    let loading = panel.writeTarget
    panel.keepPartialResult()
    #expect(panel.writeTarget == loading)
    panel.adoptServiceGroup(id: b.id)
    let adopted = panel.writeTarget
    #expect(adopted != loading && panel.activeActionText == b.contentText)
    panel.clearContent()
    #expect(panel.writeTarget != adopted)
}
