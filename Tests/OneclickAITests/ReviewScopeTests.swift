import Foundation
import OneclickReview
import Testing
@testable import OneclickAI

@MainActor
@Test func flaggedActionCountsOnlyCheckedFlagsAndTracksUndo() async throws {
    let original = "Send the memo at 15:45 using https://old.example/guide for review."
    let revision = "Share the note at 16:30 using https://new.example/notes for review."
    let comparison = try await DraftReview.compare(original, revision)
    var state = DraftReviewSession(try #require(comparison))
    try #require(state.marked == [2, 3])
    state.choose(false, at: 1)
    #expect(DraftReviewSheet.keepMarkedTitle(state) == tr("标记处保留原文"))
    state.choose(false, at: 2)
    let pending = tr("标记处保留原文（剩余 \(1) 处）")
    let done = tr("所有标记处已保留原文")
    #expect(DraftReviewSheet.keepMarkedTitle(state) == pending)
    #expect(state.canKeepMarked)
    state.keepMarked()
    #expect(state.excluded == [1, 2, 3])
    #expect(DraftReviewSheet.keepMarkedTitle(state) == done)
    #expect(!state.canKeepMarked)
    state.nextMarked()
    #expect(state.focus == 2)
    state.undo()
    #expect(state.excluded == [1, 2])
    #expect(DraftReviewSheet.keepMarkedTitle(state) == pending)
    state.redo()
    #expect(DraftReviewSheet.keepMarkedTitle(state) == done)
    state.chooseAll(true)
    #expect(DraftReviewSheet.keepMarkedTitle(state) == tr("标记处保留原文"))
}

@Test func reviewBulkLabelsDistinguishAllCurrentAndRemainingEdits() {
    for language in [InterfaceLanguage.english, .simplifiedChinese] {
        let bundle = language.bundle
        let english = language == .english
        let all = String(localized: "保留全部原文", bundle: bundle)
        let here = String(localized: "此处保留原文", bundle: bundle)
        let total = String(localized: "\(5) 处标记", bundle: bundle)
        let flagged = String(localized: "标记处保留原文（剩余 \(3) 处）", bundle: bundle)
        #expect(all == (english ? "Reject all" : "保留全部原文"))
        #expect(here == (english ? "Keep original here" : "此处保留原文"))
        #expect(total == (english ? "5 flagged" : "5 处标记"))
        #expect(flagged == (english ? "Keep original for flagged edits (3 left)" : "标记处保留原文（剩余 3 处）"))
    }
}
