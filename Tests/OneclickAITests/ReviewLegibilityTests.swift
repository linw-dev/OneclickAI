import OneclickReview
import Testing
@testable import OneclickAI

@MainActor
@Test func reviewListDistinguishesWhitespaceWithoutChangingTheReviewedText() async throws {
    let spaces = String(repeating: " ", count: 64)
    let longer = String(repeating: " ", count: 74)
    let cases = [
        ("\r", "\n"), ("\r\n", "\n"), ("\u{2028}", "\u{2029}"),
        (" ", "\u{a0}"), ("\u{a0}", "\u{202f}"), (spaces, longer)
    ]
    for (before, after) in cases {
        let value = try await DraftReview.compare(before, after)
        let review = try #require(value)
        let edit = try #require(review.edits.first)
        let original = DraftReviewSheet.visible(edit.original)
        let proposed = DraftReviewSheet.visible(edit.proposed)
        #expect(original != proposed)
        if before == spaces {
            let label = DraftReviewSheet.choiceLabel(edit)
            #expect(label.contains(tr("空格数 \(64)")) && label.contains(tr("空格数 \(74)")))
            #expect(original.contains("64") && proposed.contains("74"))
        }
        #expect(review.preview().text.utf8.elementsEqual(after.utf8))
        #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(before.utf8))
    }
}

@MainActor
@Test func reviewOfLongTokensShowsTheActualChangeWithoutSplittingCharacters() async throws {
    let long = String(repeating: "x", count: DraftReview.byteLimit - 3)
    let path = "https://demo.invalid/" + String(repeating: "稿👩🏽‍💻", count: 400)
    for (common, before, after, tail) in [
        (long, "old", "new", ""),
        (path, "👩🏽‍💻", "👩🏻‍💻", "?doc=1"),
        (path, "e\u{301}", "e\u{308}", "/suffix"),
    ] {
        let a = common + before + tail
        let b = common + after + tail
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        let edit = try #require(review.edits.first)
        var session = DraftReviewSession(review)
        #expect(session.focusOffsets == [common.utf16.count])
        let label = DraftReviewSheet.choiceLabel(edit, offset: session.focusOffsets[0])
        #expect(label.contains(before) && label.contains(after))
        #expect(!label.contains("�") && label.count < 200)
        #expect(session.preview.text.utf8.elementsEqual(b.utf8))
        session.toggleFocused()
        #expect(session.preview.text.utf8.elementsEqual(a.utf8))
        session.undo()
        #expect(session.preview.text.utf8.elementsEqual(b.utf8))
    }
}
