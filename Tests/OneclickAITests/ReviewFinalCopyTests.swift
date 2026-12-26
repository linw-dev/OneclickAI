import AppKit
import OneclickReview
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test func refiningUsesASeparateSnapshotAndLeavesReviewHistoryIntact() async throws {
    let old = "目标均速16 km/h。", new = "建议速度5 m/s。"
    let compared = try await DraftReview.compare(old, new)
    var review = DraftReviewSession(try #require(compared))
    review.keepMarked()
    let snapshot = review.preview
    let picks = review.excluded
    let manual = ReviewFinalCopy(review)
    #expect(manual.text.utf8.elementsEqual(snapshot.text.utf8))
    #expect(manual.original.text.utf8.elementsEqual(old.utf8))
    #expect(manual.revision.text.utf8.elementsEqual(new.utf8))
    #expect(!manual.hasChanges && manual.version == 0)
    #expect(snapshot.text == "建议速度16 km/h。")
    manual.edit("建议速度16 km/h。")
    #expect(!manual.hasChanges && manual.version == 0)
    manual.edit("建议速度仍为 16 km/h。")
    #expect(manual.hasChanges && manual.version == 1)
    #expect(review.preview === snapshot && review.excluded == picks)
    review.undo()
    #expect(review.preview.text.utf8.elementsEqual(new.utf8))
    #expect(manual.text == "建议速度仍为 16 km/h。")
    review.redo()
    #expect(review.preview.text.utf8.elementsEqual(snapshot.text.utf8))
    manual.edit(snapshot.text)
    #expect(!manual.hasChanges && manual.version == 2)
}

@MainActor
@Test func finalCopyGuardsComposingStaleAndDifferentUnicodeBuffers() async throws {
    let compared = try await DraftReview.compare("Tea", "Café")
    let manual = ReviewFinalCopy(DraftReviewSession(try #require(compared)))
    let nfd = "Cafe\u{301}"
    #expect(manual.canExport(liveText: "Café", composing: false, current: true))
    #expect(!manual.canExport(liveText: "Café", composing: true, current: true))
    #expect(!manual.canExport(liveText: "Café", composing: false, current: false))
    #expect(!manual.canExport(liveText: nfd, composing: false, current: true))
    manual.edit(nfd)
    #expect(manual.hasChanges && manual.version == 1)
    manual.edit(nfd)
    #expect(manual.version == 1)
    #expect(manual.canExport(liveText: nfd, composing: false, current: true))
    #expect(!manual.canExport(liveText: "Café", composing: false, current: true))
    manual.edit("")
    #expect(manual.hasChanges && manual.version == 2)
    #expect(!manual.canExport(liveText: "", composing: false, current: true))
}

@MainActor
@Test func finalCopyAndReferenceUseIndependentTextViewsAndUndo() async throws {
    let old = "茶\r\nKeep at 15:00.", new = "茶\r\nStay at 17:30."
    let comparison = try await DraftReview.compare(old, new)
    var state = DraftReviewSession(try #require(comparison))
    state.keepMarked()
    let manual = ReviewFinalCopy(state)
    let view = ReviewFinalEditor(draft: manual, monospaced: false, destination: "Unrelated",
                                 replacesInput: true, isCurrent: { true },
                                 back: { _ in }, use: { _ in Issue.record("Unexpected export") })
    let host = NSHostingView(rootView: view.frame(width: 712, height: 408))
    host.frame.size = NSSize(width: 712, height: 408)
    host.layoutSubtreeIfNeeded()
    func editors(_ node: NSView) -> [NSTextView] {
        if let field = node as? NSTextView { return [field] }
        return node.subviews.flatMap { editors($0) }
    }
    let fields = editors(host)
    let final = try #require(manual.editor.view)
    let source = try #require(fields.first { !$0.isEditable })
    #expect(fields.count == 2 && source !== final)
    #expect(source.string.utf8.elementsEqual(new.utf8) && source.isSelectable)
    #expect(final.isEditable && final.allowsUndo && !final.isRichText && !source.isRichText)
    #expect(final.accessibilityLabel() == tr("成稿"))
    #expect(source.accessibilityLabel() == tr("修订稿"))
    #expect(final.string.utf8.elementsEqual(state.preview.text.utf8))
    let text = "📦 e\u{301}\t调整后\r\n"
    final.insertText(text, replacementRange: NSRange(location: 0, length: 0))
    final.breakUndoCoalescing()
    host.layoutSubtreeIfNeeded()
    #expect(manual.text.utf8.elementsEqual((text + state.preview.text).utf8))
    #expect(manual.hasChanges)
    let history = try #require(final.undoManager)
    history.undo()
    host.layoutSubtreeIfNeeded()
    #expect(!manual.hasChanges && final.string.utf8.elementsEqual(state.preview.text.utf8))
    history.redo()
    host.layoutSubtreeIfNeeded()
    #expect(manual.text.utf8.elementsEqual((text + state.preview.text).utf8))
    #expect(source.string.utf8.elementsEqual(new.utf8) && state.canUndo)
}

@MainActor
@Test func aHandEditedCopyCanReplaceThenRestoreExistingInput() async throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let working = "Cafe\u{301}\r\n🌻"
    model.edit(working)
    let old = "到站 8:00", new = "出发 9:00"
    #expect(model.openOffline(.drafts(original: old, revision: new)))
    let id = model.comparison.version
    let compared = try await DraftReview.compare(old, new)
    let manual = ReviewFinalCopy(DraftReviewSession(try #require(compared)))
    manual.edit("请于 8:00 到站。\r\n")
    #expect(model.acceptReview(manual.text, from: id))
    #expect(model.input.utf8.elementsEqual(manual.text.utf8) && model.canRestore)
    model.restoreInput()
    #expect(model.input.utf8.elementsEqual(working.utf8))
    model.select(.compare)
    #expect(model.comparison.pair.original == old && model.comparison.pair.revision == new)
}

@MainActor
@Test func finalCopyRoundTripKeepsOnlyTheCurrentPreviewsSelection() async throws {
    let book = "📔 周三"
    let ending = "Cafe\u{301}."
    let old = "Cost £5.\r\n\(book)\r\nCall at 8:30. \(ending)"
    let revision = "Cost £300.\r\n\(book)\r\nCall at 10:30. \(ending)"
    let comparison = try await DraftReview.compare(old, revision)
    let review = try #require(comparison)
    var state = DraftReviewSession(review)
    let selection = ReviewTextPane.ReadingSelection()
    func mount(_ session: DraftReviewSession) throws -> (NSScrollView, NSTextView) {
        let scroll = NativeTextPane.makeScrollView()
        let pane = ReviewTextPane(preview: session.preview, excluded: session.excluded, focus: session.focus,
                                  reveal: session.reveal, monospaced: false, sessionID: session.id,
                                  readingSelection: selection)
        pane.apply(to: scroll, coordinator: pane.makeCoordinator())
        let text = try #require(scroll.documentView as? NSTextView)
        return (scroll, text)
    }
    state.keepMarked()
    try #require(state.excluded.count >= 2)
    let ranges = [book, ending].map { NSValue(range: (state.preview.text as NSString).range(of: $0)) }
    weak var released: NSTextView?
    let affinity: NSSelectionAffinity = try autoreleasepool {
        let (scroll, first) = try mount(state)
        first.setSelectedRanges(ranges, affinity: .upstream, stillSelecting: false)
        selection.remember(state.preview)
        released = first
        return withExtendedLifetime(scroll) { first.selectionAffinity }
    }
    try await waitForAppState { released == nil }
    let copy = ReviewFinalCopy(state)
    copy.edit("Fictional change")
    let (secondParent, second) = try mount(state)
    defer { withExtendedLifetime(secondParent) {} }
    #expect(second.selectedRanges == ranges && second.selectionAffinity == affinity)
    #expect(second.string.utf8.elementsEqual(old.utf8))
    let (_, third) = try mount(state)
    #expect(third.selectedRange() == NSRange())
    third.setSelectedRange(ranges[0].rangeValue)
    selection.remember(state.preview)
    var other = DraftReviewSession(review)
    other.keepMarked()
    #expect(other.preview !== state.preview)
    #expect(other.preview.text.utf8.elementsEqual(state.preview.text.utf8))
    let (_, different) = try mount(other)
    #expect(different.selectedRange() == NSRange())
    state.undo()
    #expect(state.preview.text.utf8.elementsEqual(revision.utf8))
}

@MainActor
@Test func clearingMarkedTextKeepsTheHandEditedCopyExportable() async throws {
    let compared = try await DraftReview.compare("Buy a ticket.", "Book a ticket.")
    let draft = ReviewFinalCopy(DraftReviewSession(try #require(compared)))
    let editor = ReviewFinalEditor(draft: draft, monospaced: false, destination: "", replacesInput: false,
                                   isCurrent: { true }, back: { _ in }, use: { _ in })
    let host = NSHostingView(rootView: editor.frame(width: 712, height: 408))
    host.layoutSubtreeIfNeeded()
    let view = try #require(draft.editor.view)
    let current = NSRange(location: NSNotFound, length: 0)
    view.setSelectedRange((view.string as NSString).range(of: "ticket"))
    view.setMarkedText("pin", selectedRange: NSRange(location: 3, length: 0), replacementRange: current)
    #expect(view.hasMarkedText() && !draft.hasChanges)
    view.setMarkedText("", selectedRange: NSRange(), replacementRange: current)
    try #require(!view.hasMarkedText() && view.string == "Book a .")
    try await waitForAppState { !draft.editor.isComposing }
    host.layoutSubtreeIfNeeded()
    #expect(draft.hasChanges && draft.version == 1)
    #expect(draft.canExport(liveText: view.string, composing: view.hasMarkedText(), current: true))
    let history = try #require(view.undoManager)
    history.undo()
    #expect(!draft.hasChanges && draft.text == "Book a ticket.")
    history.redo()
    #expect(draft.text == "Book a .")
}
