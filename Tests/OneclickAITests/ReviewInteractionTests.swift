import AppKit
import OneclickReview
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test func reviewDetailsShowCompleteSelectablePlainText() async throws {
    let old = "https://old.invalid/路径/" + String(repeating: "e\u{301}-", count: 35) + "?doc=7"
    let new = "https://new.invalid/路径/" + String(repeating: "é-", count: 35) + "?doc=8"
    for (before, after) in [(old, new), (old, ""), ("", new)] {
        let review = try await DraftReview.compare(before, after)
        let edit = try #require(review?.edits.first)
        let host = NSHostingView(rootView: ReviewDetailView(edit: edit, monospaced: false))
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()

        func fields(in view: NSView) -> [NSTextView] {
            if let text = view as? NSTextView { return [text] }
            return view.subviews.flatMap { fields(in: $0) }
        }
        let views = fields(in: host)
        let parts = [(tr("修改前"), before), (tr("修改后"), after)].filter { !$0.1.isEmpty }
        #expect(views.count == parts.count)
        for (label, value) in parts {
            let view = try #require(views.first { $0.accessibilityLabel() == label })
            #expect(view.string.utf8.elementsEqual(value.utf8))
            #expect(view.isSelectable && !view.isEditable && !view.isRichText)
            #expect(!view.isAutomaticLinkDetectionEnabled)
            let storage = try #require(view.textStorage)
            storage.enumerateAttribute(.link, in: NSRange(location: 0, length: storage.length)) { link, _, _ in
                #expect(link == nil)
            }
        }
    }
}

@MainActor
@Test func reviewChoicesLeaveBothDraftSelectionsAndUndoStacksIntact() async throws {
    let model = DraftComparison()
    model.prepare(original: "Send at 15:45", revision: "Share at 16:30")
    let host = NSHostingView(rootView: DraftComparisonView(model: model, ready: { true }, accept: { _, _ in }))
    host.frame.size = NSSize(width: 750, height: 315)
    host.layoutSubtreeIfNeeded()
    let original = try #require(model.originalEditor.view)
    let revision = try #require(model.revisionEditor.view)
    let selection = NSRange(location: 1, length: 3)
    for view in [original, revision] {
        view.insertText("!", replacementRange: NSRange(location: view.string.utf16.count, length: 0))
        view.breakUndoCoalescing()
        view.setSelectedRange(selection)
    }
    let comparison = try await DraftReview.compare(model.pair.original, model.pair.revision)
    var session = DraftReviewSession(try #require(comparison))
    session.keepMarked()
    #expect(session.preview.text == "Share at 15:45!")
    session.undo()
    #expect(session.preview.text == "Share at 16:30!")
    host.layoutSubtreeIfNeeded()
    #expect(original.selectedRange() == selection && revision.selectedRange() == selection)
    let leftUndo = try #require(original.undoManager)
    let rightUndo = try #require(revision.undoManager)
    #expect(leftUndo !== rightUndo && leftUndo.canUndo && rightUndo.canUndo)
    rightUndo.undo()
    #expect(model.pair.original == "Send at 15:45!" && model.pair.revision == "Share at 16:30")
    #expect(original.selectedRange() == selection)
    leftUndo.undo()
    host.layoutSubtreeIfNeeded()
    #expect(model.pair.original == "Send at 15:45" && model.pair.revision == "Share at 16:30")
}
