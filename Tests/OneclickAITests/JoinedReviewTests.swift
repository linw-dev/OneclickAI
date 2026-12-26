import AppKit
import OneclickReview
import Testing
@testable import OneclickAI

@MainActor
@Test func aMixedLinkAndSpaceKeepExactSlicesAndOpenAtAWholeCharacter() async throws {
    for leading in ["\u{600}", "\u{110bd}"] {
        let prefix = "📎 Header\r\n"
        let url = "https://a.test/P"
        let old = prefix + url + leading + "\t"
        let new = prefix + "https://b.test/Q "
        let comparison = try await DraftReview.compare(old, new)
        let review = try #require(comparison)
        try #require(review.edits.count == 2)
        var session = DraftReviewSession(review)
        session.keepMarked()
        session.select(1)
        let chosen = session.preview
        let joined = prefix + url + leading + " "
        #expect(chosen.text.utf8.elementsEqual(joined.utf8))
        let split = (prefix + url + leading).utf16.count
        #expect(chosen.ranges == [
            NSRange(location: prefix.utf16.count, length: (url + leading).utf16.count),
            NSRange(location: split, length: 1)
        ])
        for (index, fragment) in [url + leading, " "].enumerated() {
            let actual = (chosen.text as NSString).substring(with: chosen.ranges[index])
            #expect(actual.utf8.elementsEqual(fragment.utf8))
        }
        let copy = ReviewFinalCopy(session)
        #expect(copy.text.utf8.elementsEqual(joined.utf8))
        #expect(copy.insertionPoint == NSRange(location: (prefix + url).utf16.count, length: 0))
    }
}

@MainActor
@Test func theSameMixedPreviewPreservesOnlySelectionsEndingAtACharacterBoundary() async throws {
    for suffix in ["", "\u{0}", "\u{600}", "\u{110bd}"] {
        let url = "http://a" + suffix
        let comparison = try await DraftReview.compare(url + "\t│1", "http://b │2")
        let review = try #require(comparison)
        try #require(review.edits.count == 3)
        let marked = NSRange(location: 0, length: url.utf16.count)
        let expected = suffix.isEmpty || suffix == "\u{0}" ? marked : NSRange()
        for undoAll in [false,true] {
            var session = DraftReviewSession(review)
            session.choose(false, at: 0)
            session.select(1)
            session.chooseAll(false)
            let scroll = NativeTextPane.makeScrollView()
            scroll.frame = NSRect(x: 0, y: 0, width: 530, height: 310)
            scroll.layoutSubtreeIfNeeded()
            let view = try #require(scroll.documentView as? NSTextView)
            let coordinator = ReviewTextPane.Coordinator()
            func render(_ value: DraftReviewSession) {
                let pane = ReviewTextPane(preview: value.preview, excluded: value.excluded,
                                          focus: value.focus, reveal: value.reveal, monospaced: false,
                                          sessionID: value.id)
                pane.apply(to: scroll, coordinator: coordinator)
            }
            render(session)
            view.setSelectedRange(marked)
            if undoAll {
                session.undo()
            } else {
                session.choose(true, at: 2)
                render(session)
                session.choose(true, at: 1)
            }
            render(session)
            #expect(session.excluded == [0] && session.focus == 1)
            #expect(view.string.utf8.elementsEqual((url + " │2").utf8))
            #expect(view.selectedRange() == expected)
        }
    }
}
