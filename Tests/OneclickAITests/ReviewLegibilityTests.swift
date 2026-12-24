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
