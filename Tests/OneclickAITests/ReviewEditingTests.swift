import OneclickReview
import Testing
@testable import OneclickAI

@MainActor
private func editingReview() async throws -> DraftReviewSession {
    let result = try await DraftReview.compare("Send the draft at 15:00.\r\nCafé", "Share the draft at 16:00.\r\nCafé")
    let review = try #require(result)
    try #require(review.edits.count == 2)
    return DraftReviewSession(review)
}

@MainActor
@Test func onlyActualHandEditsStayInTheCurrentReview() async throws {
    let session = try await editingReview()
    var editing = ReviewEditingSession()
    for changed in ["", "Share the draft at 16:00.\r\nCafe\u{301}"] {
        editing.open(session)
        let first = try #require(editing.visit)
        first.draft.edit(changed)
        first.draft.showOriginal = true
        editing.leave(first, discarding: false)
        #expect(editing.saved === first.draft)
        #expect(editing.canReview)

        editing.open(session)
        let next = try #require(editing.visit)
        #expect(next.id != first.id && next.draft === first.draft)
        #expect(next.draft.text.utf8.elementsEqual(changed.utf8))
        #expect(next.draft.showOriginal)
        editing.leave(first, discarding: true)
        #expect(editing.visit?.id == next.id && next.draft.hasChanges)
        next.draft.edit(session.preview.text)
        editing.leave(next, discarding: false)
        #expect(editing.saved == nil && editing.canReview)
        editing.request(.close, in: session)
        #expect(editing.confirmation == nil)
    }
}

@MainActor
@Test func resumingThePreviousChoicesIsOneUndoableReviewStep() async throws {
    for intent in [ReviewEditingSession.Intent.startOver, .close, .usePreview] {
        var session = try await editingReview()
        var editing = ReviewEditingSession()
        session.choose(false, at: 1)
        editing.open(session)
        let visit = try #require(editing.visit)
        visit.draft.edit("手写 👩🏽‍💻")
        editing.leave(visit, discarding: false)
        session.chooseAll(true)
        session.choose(false, at: 0)
        if intent == .startOver { editing.open(session) }
        else { editing.request(intent, in: session) }
        let prompt = try #require(editing.confirmation)
        #expect(prompt.intent == intent && !editing.canReview)
        #expect(editing.visit == nil && session.excluded == [0])
        editing.isConfirming = false // SwiftUI can dismiss the binding first.
        #expect(!editing.canReview)
        let restored = editing.resolve(prompt, in: &session, restoringChoices: true)
        #expect(restored && session.excluded == [1])
        editing.open(session)
        let resumed = try #require(editing.visit)
        #expect(resumed.draft === visit.draft && resumed.draft.text == "手写 👩🏽‍💻")
        editing.leave(resumed, discarding: false)
        session.undo()
        #expect(session.excluded == [0] && editing.saved?.matches(session) == false)
        session.redo()
        #expect(session.excluded == [1] && editing.saved?.matches(session) == true)
    }
}

@MainActor
@Test func cancelledRepeatedAndStalePromptsCannotDiscardEdits() async throws {
    var session = try await editingReview()
    var editing = ReviewEditingSession()
    editing.open(session)
    let first = try #require(editing.visit)
    first.draft.edit("Keep me")
    editing.leave(first, discarding: false)
    let other = DraftReviewSession(session.review)
    editing.open(other)
    #expect(editing.canReview && editing.saved?.matches(other) == false)

    editing.request(.close, in: session)
    let cancelled = try #require(editing.confirmation)
    editing.cancel(cancelled)
    editing.request(.usePreview, in: session)
    let second = try #require(editing.confirmation)
    editing.cancel(cancelled)
    let late = editing.resolve(cancelled, in: &session)
    #expect(!late && editing.confirmation?.id == second.id)
    // A new preview can contain the same bytes as the original question.
    session.chooseAll(false)
    session.undo()
    let stale = editing.resolve(second, in: &session)
    #expect(!stale && editing.canReview && editing.saved?.text == "Keep me")

    session.chooseAll(false)
    editing.open(session)
    let fresh = try #require(editing.confirmation)
    let resolved = editing.resolve(fresh, in: &session)
    #expect(resolved && editing.saved == nil && !first.draft.hasChanges)
    editing.open(session)
    let current = try #require(editing.visit)
    #expect(current.draft !== first.draft && current.draft.text == session.preview.text)
    current.draft.edit("Another edit")
    editing.leave(current, discarding: false)
    let repeated = editing.resolve(fresh, in: &session)
    #expect(!repeated && editing.saved === current.draft)
    editing.finish()
    #expect(editing.saved == nil && !current.draft.hasChanges)
}

@MainActor
@Test func discardingOrFinishingAnEditorClearsTheCopyAndKeepsReviewChoices() async throws {
    var session = try await editingReview()
    session.choose(false, at: 0)
    var editing = ReviewEditingSession()
    for discard in [true, false] {
        editing.open(session)
        let visit = try #require(editing.visit)
        visit.draft.edit("Transient")
        if discard { editing.leave(visit, discarding: true) }
        else { editing.finish() }
        #expect(editing.canReview && editing.saved == nil)
        #expect(!visit.draft.hasChanges && visit.draft.text == session.preview.text)
        #expect(session.excluded == [0] && session.canUndo)
    }
}
