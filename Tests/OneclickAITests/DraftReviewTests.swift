import AppKit
import Testing
@testable import OneclickAI

private func review(_ before: String, _ after: String) async throws -> DraftReview {
    let value = try await DraftReview.compare(before, after)
    let review = try #require(value)
    let none = Set(review.edits.map(\.id))
    #expect(review.preview(rejecting: []).text.utf8.elementsEqual(after.utf8))
    #expect(review.preview(rejecting: none).text.utf8.elementsEqual(before.utf8))
    return review
}

@Test func reviewPreservesPunctuationUnicodeAndOriginalBytes() async throws {
    let samples = ["", " \r\n ", "👩🏽‍💻", "🌱", "e\u{301}", "é", "\u{0}", "\u{85}", "hello 世界", "👨‍👩‍👧‍👦", "同\n一", "\"A\""]
    for first in samples {
        for second in samples {
            let value = try await review(first, second)
            #expect(value.edits.isEmpty == first.utf8.elementsEqual(second.utf8))
        }
    }
    let emoji = try await review("Test 👩🏽‍💻.", "Test 👩🏼‍💻.")
    #expect(emoji.edits.first?.original.contains("👩🏽‍💻") == true)
    #expect(emoji.edits.first?.proposed.contains("👩🏼‍💻") == true)
}

@Test func reviewKeepsIndividualEditsAndRestoresOriginalLineBreaks() async throws {
    let draft = "First    line.\r\nNext   one.\n\n请在\n周五前提交。"
    let proposal = "First line.\r\nNext one.\n\n请在周五前提交。"
    let value = try await review(draft, proposal)
    #expect(value.edits.map(\.line) == [1, 2, 4])
    #expect(!value.grouped)
    #expect(value.edits.last?.original == "\n" && value.edits.last?.proposed == "")
    #expect(value.preview(rejecting: [0, 2]).text == "First    line.\r\nNext one.\n\n请在\n周五前提交。")
    let edit = try #require(value.edits.first)
    #expect(value.context(for: edit).left == "First" && value.context(for: edit).right.hasPrefix("line."))
    let rewrite = try await review("Send the draft by Friday.", "Share the prototype by Monday.")
    #expect(rewrite.edits.count == 3)
    #expect(rewrite.preview(rejecting: [2]).text == "Share the prototype by Friday.")
}

@Test func reviewBoundsDenseAndUnrelatedChanges() async throws {
    let spacing = try await review(String(repeating: "项   目\n", count: 5_000), String(repeating: "项 目\n", count: 5_000))
    #expect(spacing.grouped && spacing.edits.count <= DraftReview.groupLimit)
    let rewrite = try await review(String(repeating: "甲", count: 12_000), String(repeating: "乙", count: 12_000))
    #expect(rewrite.grouped && rewrite.edits.count == 1)
    let limit = String(repeating: "a", count: DraftReview.byteLimit)
    #expect(DraftReview.supported(limit, limit))
    let large = try await DraftReview.compare(limit, limit + "!")
    #expect(large == nil)
}

@Test func reviewSeparatesDistantEditsAcrossRepeatedUnicodeText() async throws {
    let body = String(repeating: "一行 👩🏽‍💻 e\u{301}\r\n", count: 3_000)
    let value = try await review("old\n\(body)tomorrow", "new\n\(body)today")
    try #require(!value.grouped)
    #expect(value.edits.map(\.line) == [1, 3_002])
    #expect(value.preview(rejecting: [0]).text.utf8.elementsEqual("old\n\(body)today".utf8))
    #expect(value.preview(rejecting: [1]).text.utf8.elementsEqual("new\n\(body)tomorrow".utf8))
}

@Test func reviewAlignsInsertionsAndDeletionsWithoutChangingSharedBytes() async throws {
    let first = String(repeating: "甲乙", count: 2_000)
    let second = String(repeating: "申酉", count: 1_000)
    let draft = "前\(first)🙂\(second)结尾"
    let proposal = "\(first)👨‍👩‍👧‍👦\(second)!"
    let value = try await review(draft, proposal)
    try #require(!value.grouped)
    #expect(value.edits.map(\.original) == ["前", "🙂", "结尾"])
    #expect(value.edits.map(\.proposed) == ["", "👨‍👩‍👧‍👦", "!"])
    #expect(value.preview(rejecting: [0, 2]).text == "前\(first)👨‍👩‍👧‍👦\(second)结尾")
    #expect(value.preview(rejecting: []).ranges.first == NSRange(location: 0, length: 0))
    let inverse = try await review(proposal, draft)
    #expect(inverse.preview(rejecting: [1]).text == "前\(first)👨‍👩‍👧‍👦\(second)结尾")
}

@Test func reviewSeparatesUpToTheFullBudgetOfSparseWordReplacements() async throws {
    let gap = String(repeating: "word ", count: 100) + "\n"
    let before = String(repeating: "old " + gap, count: DraftReview.groupLimit)
    let after = String(repeating: "new " + gap, count: DraftReview.groupLimit)
    let value = try await review(before, after)
    try #require(!value.grouped)
    #expect(value.edits.count == DraftReview.groupLimit)
    let alternate = Set(value.edits.indices.filter { $0.isMultiple(of: 2) })
    let expected = String(repeating: "old " + gap + "new " + gap, count: DraftReview.groupLimit / 2)
    #expect(value.preview(rejecting: alternate).text.utf8.elementsEqual(expected.utf8))
}

@Test func reviewFallsBackToExactAlignmentWhenTheShortSearchRunsOut() async throws {
    let before = String(repeating: "old alpha beta gamma\n", count: 200)
    let after = String(repeating: "new alpha beta gamma\n", count: 200)
    let value = try await review(before, after)
    #expect(!value.grouped && value.edits.count == 200)
    #expect(value.edits.allSatisfy { $0.original == "old" && $0.proposed == "new" })
    #expect(value.edits.last?.line == 200)
}

@Test func reviewAlignsAsciiAndUnicodePathsAndTrimsOnlySharedWhitespace() async throws {
    let ascii = (0..<128).map { String(UnicodeScalar($0)!) }.joined(separator: " ")
    let draft = "\(ascii) long_12345\r\n\told word\r\nend"
    let result = "\(ascii) long_12345\r\n\tnew word\r\nend🙂"
    let value = try await review(draft, result)
    #expect(value.edits.map(\.original) == ["old", ""])
    #expect(value.edits.map(\.proposed) == ["new", "🙂"])
    let line = ascii.filter(\.isNewline).count + 2
    #expect(value.edits.map(\.line) == [line, line + 1])
    #expect(value.preview(rejecting: [0]).text == draft + "🙂")
    let spacing = try await review("a  b\r\nc", "a b\nc")
    #expect(spacing.edits.map(\.original) == ["  ", "\r\n"])
    #expect(spacing.edits.map(\.proposed) == [" ", "\n"])
    let indent = try await review("a\r\n    b", "a\r\n  b")
    #expect(indent.edits.first?.line == 2 && indent.edits.first?.original == "    ")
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

@Test func cancelledComparisonDoesNotReopenAnOldReview() async {
    let task = Task {
        while !Task.isCancelled { await Task.yield() }
        return try await DraftReview.compare("draft", "proposal")
    }
    task.cancel()
    await #expect(throws: CancellationError.self) { _ = try await task.value }
}

@Test func reviewPreviewUsesExactUTF16RangesWithMixedDecisions() async throws {
    let before = "A 🧑‍💻\r\nB \u{301}C\nHello 👋"
    let after = "A 🧑🏽‍💻\nB 中文\tC\nHello 🌍"
    let review = try await review(before, after)
    #expect(review.edits.count >= 2)
    for choice in [Set<Int>(), [0], Set(review.edits.map(\.id))] {
        let preview = review.preview(rejecting: choice)
        let string = preview.text as NSString
        for edit in review.edits {
            let range = preview.ranges[edit.id]
            let expected = choice.contains(edit.id) ? edit.original : edit.proposed
            #expect(string.substring(with: range).utf8.elementsEqual(expected.utf8))
        }
    }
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

@Test func reviewKeepsAChangedLinkWholeAndDoesNotFollowIt() async throws {
    let old = "HTTPS://例子.example/a/guide?team=blue#draft"
    let new = "https://docs.example/b/plan?team=red#note"
    let value = try await review("参阅「\(old)」，时间不变。", "参阅「\(new)」，时间不变。")
    let entry = try #require(value.edits.first)
    #expect(value.edits.count == 1 && entry.details == .link)
    #expect(entry.original == old && entry.proposed == new)
    let changed = try await review("Send the file via http://a.invalid/old?item=1 anytime.",
                                   "Share the file via https://b.invalid/new?item=2 anytime.")
    #expect(changed.edits.map(\.details) == [[], [.number, .link]])
    #expect(changed.preview(rejecting: [1]).text == "Share the file via http://a.invalid/old?item=1 anytime.")
}

@Test func reviewTreatsCompoundAmountsTimesAndDatesAsUnits() async throws {
    for (old, new) in [
        ("18.25", "19.75"), ("−0.45%", "+1.35%"), ("1,200.50", "2,599.99"),
        ("1\u{202f}234,50", "4\u{202f}567,10"), ("0.1e-2", "3.8e+5"),
        ("15:45", "16:30"), ("2026-04-17", "2027-05-18"), ("12/06", "10/09"),
        ("2026年12月23", "2027年11月24"), ("１２３４", "１５３６"), ("١٢٫٣٤", "٥٦٫٧٨")
    ] {
        let pair = try await review("A \(old) Z", "A \(new) Z")
        #expect(pair.edits.map(\.original) == [Substring(old)])
        #expect(pair.edits.map(\.proposed) == [Substring(new)])
        #expect(pair.edits.map(\.details) == [.number])
    }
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
