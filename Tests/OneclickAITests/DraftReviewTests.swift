import AppKit
import OneclickReview
import Testing
@testable import OneclickAI

private func review(_ before: String, _ after: String) async throws -> DraftReview {
    let value = try await DraftReview.compare(before, after)
    return try #require(value)
}

@Test func reviewNavigationDoesNotChangeChoicesOrRebuildThePreview() async throws {
    let value = try await review("Send the draft by Friday.", "Share the prototype by Monday.")
    var session = DraftReviewSession(value)
    let initial = session.preview
    #expect(session.focus == 0 && !session.canGoBack && session.canGoForward)
    session.move(.previous)
    session.move(.next)
    session.move(.next)
    session.move(.next)
    #expect(session.focus == 2 && session.canGoBack && !session.canGoForward)
    let request = session.reveal
    session.select(2)
    #expect(session.reveal > request)
    session.select(-1)
    session.choose(false, at: value.edits.count)
    #expect(session.preview === initial && session.excluded.isEmpty && !session.canUndo)
    session.toggleFocused()
    #expect(session.focus == 2 && session.excluded == [2])
    #expect(session.preview.text == "Share the prototype by Friday.")
    session.move(.previous)
    session.undo()
    #expect(session.focus == 2 && session.preview.text == initial.text)
    session.move(.previous)
    session.redo()
    #expect(session.focus == 2 && session.excluded == [2])
}

@Test func reviewUndoRestoresIndividualChoicesAfterBulkChangesAndClearsRedoOnEdit() async throws {
    let value = try await review("Send the draft by Friday.", "Share the prototype by Monday.")
    var session = DraftReviewSession(value)
    session.choose(false, at: 1)
    let partial = session.preview.text
    session.chooseAll(false)
    session.chooseAll(false)
    #expect(session.preview.text == "Send the draft by Friday.")
    session.undo()
    #expect(session.preview.text == partial && session.canRedo)
    session.redo()
    session.chooseAll(true)
    session.undo()
    session.undo()
    #expect(session.preview.text == partial && session.focus == 1)
    session.choose(false, at: 0)
    session.redo()
    #expect(!session.canRedo && session.excluded == [0, 1])
    #expect(session.preview.text == "Send the draft by Monday.")
}

@Test func reviewSessionHandlesEmptyDraftsAndBoundsUndoHistory() async throws {
    var empty = DraftReviewSession(try await review("", ""))
    empty.chooseAll(false)
    empty.move(.next)
    empty.toggleFocused()
    empty.undo()
    empty.redo()
    #expect(empty.focus == nil && !empty.canUndo && !empty.canRedo && empty.preview.text.isEmpty)

    var session = DraftReviewSession(try await review("A", "B"))
    for _ in 0...DraftReview.groupLimit { session.toggleFocused() }
    for _ in 0..<DraftReview.groupLimit { session.undo() }
    #expect(!session.canUndo && session.canRedo)
    #expect(session.preview.text == "A")
}

@MainActor
@Test func reviewTextPaneMovesOnlyTemporaryMarksAndPreservesNativeSelection() async throws {
    var session = DraftReviewSession(try await review("A 中🙂文 B", "C 中文 D"))
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let manager = try #require(view.layoutManager)
    let coordinator = ReviewTextPane.Coordinator()
    func render() {
        ReviewTextPane(preview: session.preview, excluded: session.excluded, focus: session.focus,
                       reveal: session.reveal, monospaced: false).apply(to: scroll, coordinator: coordinator)
    }
    func marked(_ key: NSAttributedString.Key, at index: Int) -> Bool {
        manager.temporaryAttribute(key, atCharacterIndex: index, effectiveRange: nil) != nil
    }
    render()
    #expect(view.string == "C 中文 D" && !view.isEditable)
    #expect(marked(.underlineStyle, at: 0) && marked(.backgroundColor, at: 0))
    let selection = NSRange(location: 2, length: 2)
    view.setSelectedRange(selection)
    session.move(.next)
    render()
    #expect(!marked(.underlineStyle, at: 0) && marked(.backgroundColor, at: 0))
    #expect(coordinator.focusedRange == NSRange(location: 3, length: 0))
    session.move(.next)
    render()
    #expect(view.selectedRange() == selection && marked(.underlineStyle, at: 5))
    session.toggleFocused()
    render()
    #expect(view.string == "C 中文 B" && !marked(.backgroundColor, at: 5))
    #expect(marked(.underlineStyle, at: 5))
    #expect(view.textStorage?.attribute(.underlineStyle, at: 5, effectiveRange: nil) == nil)
}

@MainActor
@Test func reviewUsesVisibleSpacingAndWholeWordContextWithoutChangingTheText() {
    #expect(DraftReviewSheet.visible("\r\n \t") == "␍↵·⇥")
    #expect(DraftReviewSheet.visible("") == "∅")
    #expect(DraftReviewSheet.visible("hello world") == "hello world")
    #expect(DraftReviewSheet.snippet("The meeting starts at", length: 13, leading: true) == "… starts at")
    #expect(DraftReviewSheet.snippet("before Friday’s design review", length: 10, leading: false) == "before…")
    #expect(DraftReviewSheet.snippet("周五评审前", length: 3, leading: true) == "…评审前")
}

@Test func reviewFlagsOnlyChangedRunsInsideAGroup() async throws {
    let before = String(repeating: "x   15:00   https://docs.example/1\n", count: 300)
    let after = String(repeating: "x 15:00 https://docs.example/1\n", count: 300)
    let review = try await review(before, after)
    #expect(review.grouped)
    #expect(review.edits.allSatisfy { $0.details.isEmpty })
    var session = DraftReviewSession(review)
    session.nextMarked()
    session.keepMarked()
    #expect(session.marked.isEmpty && !session.canKeepMarked)
    #expect(!session.canUndo && session.reveal == 0)
}

@Test func reviewCanNavigateAndKeepFlaggedEditsInOneUndoStep() async throws {
    let input = "Send the memo at 15:45 using https://old.example/guide for review."
    let result = "Share the note at 16:30 using https://new.example/notes for review."
    var session = DraftReviewSession(try await review(input, result))
    try #require(session.marked == [2, 3])
    let preview = session.preview
    session.nextMarked()
    #expect(session.focus == 2 && session.preview === preview)
    session.nextMarked()
    #expect(session.focus == 3 && session.preview === preview)
    session.nextMarked()
    #expect(session.focus == 2 && !session.canUndo)
    session.choose(false, at: 1)
    session.keepMarked()
    #expect(session.excluded == [1, 2, 3] && !session.canKeepMarked)
    #expect(session.preview.text == "Share the memo at 15:45 using https://old.example/guide for review.")
    session.keepMarked()
    session.undo()
    #expect(session.excluded == [1] && session.canKeepMarked)
    session.redo()
    #expect(session.excluded == [1, 2, 3])
}

@Test func reviewFlagsInsertionsAndDeletionsAndPreservesTheOriginalUnicode() async throws {
    let input = "e\u{301} 🧑🏽‍💻\r\nRead https://old.example/a now.\r\nBudget due."
    let result = "e\u{301} 🧑🏽‍💻\r\nRead now.\r\nBudget 15.45 due."
    var session = DraftReviewSession(try await review(input, result))
    #expect(session.review.edits.map(\.details) == [.link, .number])
    session.keepMarked()
    #expect(session.preview.text.utf8.elementsEqual(input.utf8))
    session.undo()
    #expect(session.preview.text.utf8.elementsEqual(result.utf8))
}

@Test func keepMarkedRestoresWholeValuesWithoutLosingTheNewHeading() async throws {
    let rows = ["Draft", "上午9点30分", "20°C", "US$ 12.45", "12 km/h", "https://one.invalid/文档"]
    let input = rows.joined(separator: "\r\n")
    let result = ["Ready", "下午2点45分", "68°F", "CA$ 23.56", "3.3 m/s", "https://two.invalid/新的"]
        .joined(separator: "\r\n")
    var session = DraftReviewSession(try await review(input, result))
    try #require(session.marked == [1, 2, 3, 4, 5])
    session.choose(false, at: 2)
    let partial = session.preview.text
    #expect(partial.contains("\r\n20°C\r\n"))
    session.keepMarked()
    let expected = "Ready\r\n" + rows.dropFirst().joined(separator: "\r\n")
    #expect(session.preview.text.utf8.elementsEqual(expected.utf8))
    session.undo()
    #expect(session.excluded == [2] && session.preview.text.utf8.elementsEqual(partial.utf8))
    session.redo()
    #expect(session.preview.text.utf8.elementsEqual(expected.utf8))
}

@Test func keepMarkedCanRestoreAnOrderRateOffsetAndLinkTogether() async throws {
    let old = ["Draft", "PO-36-AC", "£85 per hour", "09:45 UTC+03:00", "https://old.invalid/a"]
    let new = ["Ready", "SO-47-MK", "$650 per day", "12:30 UTC-04:30", "https://new.invalid/b"]
    let prefix = "👩🏽‍💻 Cafe\u{301}\r\n"
    let input = prefix + old.joined(separator: " · ")
    let proposed = prefix + new.joined(separator: " · ")
    var session = DraftReviewSession(try await review(input, proposed))
    try #require(session.marked == [1, 2, 3, 4])
    session.keepMarked()
    let expected = prefix + "Ready · " + old.dropFirst().joined(separator: " · ")
    #expect(session.preview.text.utf8.elementsEqual(expected.utf8))
    #expect(!session.canKeepMarked)
    for index in session.marked {
        let slice = (session.preview.text as NSString).substring(with: session.preview.ranges[index])
        #expect(slice.utf8.elementsEqual(old[index].utf8))
    }
    session.undo()
    #expect(!session.canUndo && session.canRedo && session.preview.text.utf8.elementsEqual(proposed.utf8))
    session.redo()
    #expect(session.preview.text.utf8.elementsEqual(expected.utf8))
}

@MainActor
@Test(arguments: [false, true])
func aReviewDecisionKeepsOtherSelectedPassages(bulk: Bool) async throws {
    let original = (bulk ? "Updated" : "Start") + " · safe.\r\nMode e\u{301}"
    let revision = "Start · safe.\r\nMode e"
    var state = DraftReviewSession(try await review(original, revision))
    try #require(state.review.edits.count == (bulk ? 2 : 1))
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let coordinator = ReviewTextPane.Coordinator()
    func draw() {
        ReviewTextPane(preview: state.preview, excluded: state.excluded, focus: state.focus,
                       reveal: state.reveal, monospaced: false, sessionID: state.id)
            .apply(to: scroll, coordinator: coordinator)
    }
    func stable(_ text: String) -> NSValue { NSValue(range: (text as NSString).range(of: "safe")) }
    draw()
    let tail = NSValue(range: NSRange(location: revision.utf16.count - 1, length: 1))
    view.setSelectedRanges([stable(revision), tail], affinity: .downstream, stillSelecting: false)
    try #require(view.selectedRanges.count == 2)
    state.chooseAll(false)
    draw()
    #expect(view.string.utf8.elementsEqual(original.utf8))
    #expect(view.selectedRanges == [stable(original)])
}

@MainActor
@Test func changingReferenceNeverSplitsTheSelectedCharacter() async throws {
    for (last, suffix) in [("e", "\u{301}"), ("👩", "🏽‍💻"), ("🇳", "🇱")] {
        let revision = "Draft " + last
        let original = revision + suffix
        let state = DraftReviewSession(try await review(original, revision))
        let copy = ReviewFinalCopy(state)
        let scroll = NativeTextPane.makeScrollView()
        let view = try #require(scroll.documentView as? NSTextView)
        let coordinator = ReviewTextPane.Coordinator()
        func render(_ preview: DraftReview.Preview) {
            ReviewTextPane(preview: preview, excluded: copy.indices, focus: copy.focus, reveal: 0,
                           monospaced: false, isReference: true)
                .apply(to: scroll, coordinator: coordinator)
        }
        render(copy.revision)
        let range = NSRange(location: 6, length: last.utf16.count)
        view.setSelectedRange(range)
        try #require(view.selectedRange() == range)
        render(copy.original)
        #expect(view.string.utf8.elementsEqual(original.utf8))
        #expect(view.selectedRange() == NSRange(location: 6, length: 0))
        #expect(copy.text.utf8.elementsEqual(revision.utf8))
    }
}
