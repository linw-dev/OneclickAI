import Foundation
import OneclickReview

/// One editing buffer per sheet. A new visit gets a fresh command identity,
/// even if it resumes the same native text view and undo history.
@MainActor
struct ReviewEditingSession {
    struct Visit {
        let id = UUID()
        let draft: ReviewFinalCopy
    }

    enum Intent { case close, usePreview, startOver }

    struct Confirmation {
        let id = UUID()
        let intent: Intent
        let preview: DraftReview.Preview
    }

    private(set) var visit: Visit?
    private(set) var saved: ReviewFinalCopy?
    private(set) var confirmation: Confirmation?

    // The alert binding may be reset before SwiftUI calls the chosen
    // button. Keep the command blocked until that exact question resolves.
    var isConfirming = false
    var canReview: Bool { visit == nil && confirmation == nil }

    mutating func open(_ session: DraftReviewSession) {
        guard canReview else { return }
        if let saved, !saved.matches(session) {
            request(.startOver, in: session)
            return
        }
        visit = Visit(draft: saved ?? ReviewFinalCopy(session))
        saved = nil
    }

    mutating func leave(_ current: Visit, discarding: Bool) {
        guard visit?.id == current.id else { return }
        if !discarding && current.draft.hasChanges {
            current.draft.editor.keepForReview()
            saved = current.draft
        } else if discarding {
            current.draft.discardChanges()
        }
        visit = nil
    }

    mutating func finish() {
        visit?.draft.discardChanges()
        saved?.discardChanges()
        self = ReviewEditingSession()
    }

    mutating func request(_ intent: Intent, in session: DraftReviewSession) {
        guard canReview, let saved, saved.belongs(to: session) else { return }
        confirmation = Confirmation(intent: intent, preview: session.preview)
        isConfirming = true
    }

    mutating func cancel(_ question: Confirmation) {
        guard confirmation?.id == question.id else { return }
        confirmation = nil
        isConfirming = false
    }

    /// Recheck both the snapshot being exported and the draft being lost.
    mutating func resolve(_ question: Confirmation, in session: inout DraftReviewSession,
                          restoringChoices: Bool = false) -> Bool {
        guard confirmation?.id == question.id else { return false }
        cancel(question)
        guard visit == nil, let draft = saved, draft.belongs(to: session),
              question.preview === session.preview else { return false }
        if restoringChoices {
            session.restoreChoices(draft.excluded)
        } else {
            draft.discardChanges()
            saved = nil
        }
        return true
    }
}
