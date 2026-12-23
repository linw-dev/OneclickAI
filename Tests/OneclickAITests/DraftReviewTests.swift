import Foundation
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
