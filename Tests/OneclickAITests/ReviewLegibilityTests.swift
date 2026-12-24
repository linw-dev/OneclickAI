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

@MainActor
@Test func uniformSpacingCountsFullCharactersAndRejectsMixedOrPartialRuns() {
    let size = DraftReview.byteLimit
    let crlf = "CRLF"
    for (unit, expected) in [
        (" ", tr("空格数 \(size)")),
        ("\t", tr("制表符数 \(size)")),
        ("\u{a0}", tr("不换行空格数 \(size / 2)")),
        ("\r\n", tr("\(crlf) 换行数 \(size / 2)")),
        ("\u{2028}", "U+2028 × \(size / 3)")
    ] {
        let run = String(repeating: unit, count: size / unit.utf8.count)
        let slice = ("甲" + run + "乙").dropFirst().dropLast()
        #expect(DraftReviewSheet.whitespaceRun(slice) == expected)
        #expect(DraftReviewSheet.visible(slice) == expected)
        #expect(DraftReviewSheet.whitespaceRun((run + "x")[...]) == nil)
    }
    for mixed in ["", " x", " \t", "\r\n\r", "\r\n\n\n", "\u{a0}  ", "\u{2028}\u{2029}"] {
        #expect(DraftReviewSheet.whitespaceRun(mixed[...]) == nil)
    }
}

@MainActor
@Test func mixedSpacingShowsTheFirstDifferentMarkEvenAfterALongIndent() async throws {
    for (unit, count, original, proposed) in [
        (" ", 64, "\t", "\u{a0}"),
        (" \t", 38, "\t", " "),
        ("\u{a0}", 10, " ", "\t"),
        (" ", 64, "", "\t")
    ] {
        let common = String(repeating: unit, count: count)
        let value = try await DraftReview.compare(common + original, common + proposed)
        let review = try #require(value)
        let session = DraftReviewSession(review)
        let edit = try #require(review.edits.first)
        let offset = session.focusOffsets[0]
        #expect(offset == common.utf16.count)
        let before = DraftReviewSheet.visible(edit.original, offset: offset)
        let after = DraftReviewSheet.visible(edit.proposed, offset: offset)
        #expect(before.prefix(16) != after.prefix(16))
        let label = DraftReviewSheet.choiceLabel(edit)
        #expect(label.contains(before) && label.contains(after))
        if original.isEmpty { #expect(before.contains("64")) }
    }
}
