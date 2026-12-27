import AppKit
import SwiftUI
import OneclickReview
import Testing
@testable import OneclickAI

@MainActor
struct ReviewNotationTests {
    @Test func hiddenControlsHaveNamesInTheListAndCheckboxButRemainInTheText() async throws {
        for (scalar, name) in [
            ("\u{200b}", "U+200B"), ("\u{2060}", "U+2060"), ("\u{00ad}", "U+00AD"),
            ("\u{feff}", "U+FEFF"), ("\u{034f}", "U+034F"), ("\u{0000}", "U+0000"),
            ("\u{061c}", "U+061C"), ("\u{202e}", "U+202E"), ("\u{2067}", "U+2067")
        ] {
            let before = "AB"
            let after = "A" + scalar + "B"
            let result = try await DraftReview.compare(before, after)
            let review = try #require(result)
            let edit = try #require(review.edits.first)
            let row = DraftReviewSheet.visible(edit.proposed)
            let label = DraftReviewSheet.choiceLabel(edit)
            #expect(row.contains(name) && label.contains(name))
            let marker = try #require(scalar.unicodeScalars.first)
            #expect(!row.unicodeScalars.contains(marker) && !label.unicodeScalars.contains(marker))
            #expect(review.preview().text.utf8.elementsEqual(after.utf8))
            #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(before.utf8))
        }
    }

    @Test func preserveJoinersInEmojiAndIdentifyOnlyInvisibleOrIdenticalLabels() async throws {
        let emoji = "👩🏽‍💻"
        #expect(DraftReviewSheet.visible(emoji[...]) == emoji)
        for (before, after, code) in [
            ("AB", "A\u{200d}B", "U+200D"), ("☃", "☃\u{fe0f}", "U+FE0F"),
            ("·", " ", "U+00B7"), ("", "∅", "U+2205"),
            ("é", "e\u{301}", "U+00E9"), ("👨👩", "👨‍👩", "U+200D")
        ] {
            let value = try await DraftReview.compare(before, after)
            let edit = try #require(value?.edits.first)
            let label = DraftReviewSheet.choiceLabel(edit)
            #expect(label.contains(code))
            if after == "👨‍👩" { #expect(label.contains(after)) }
        }
        let ordinary = try await DraftReview.compare(emoji, "👩🏻‍💻")
        let label = DraftReviewSheet.choiceLabel(try #require(ordinary?.edits.first))
        #expect(label.contains(emoji) && !label.contains("U+200D"))
    }

    @Test func longRunsAndCombinedCharactersStayBounded() async throws {
        let run = String(repeating: "\u{200b}", count: 512)
        let first = "a" + String(repeating: "\u{34f}", count: 32_000)
        let second = first + "\u{34f}"
        let visible = DraftReviewSheet.visible(run[...])
        #expect(visible.contains("U+200B") && visible.contains("512") && visible.count < 32)
        let value = try await DraftReview.compare(first, second)
        let edit = try #require(value?.edits.first)
        let label = DraftReviewSheet.choiceLabel(edit)
        #expect(label.utf8.count < 320 && label.contains("U+034F"))
        #expect(value?.preview().text.utf8.elementsEqual(second.utf8) == true)
    }

    @Test func unchangedContextCannotHideOrReverseTheChoice() {
        let run = "a" + String(repeating: "\u{034f}", count: 32_000)
        for leading in [true, false] {
            for sample in ["\u{202e}price", "\u{2067}", run, "text\u{0}\t", run + " compared to a very long context " + run] {
                let label = DraftReviewSheet.snippet(sample[...], length: 14, leading: leading)
                #expect(!label.unicodeScalars.contains { $0.properties.generalCategory == .control ||
                    $0.properties.isDefaultIgnorableCodePoint })
                #expect(label.utf8.count < 128)
            }
            let emoji = " 👩🏽‍💻a"
            #expect(DraftReviewSheet.snippet(emoji[...], length: 14, leading: leading) == emoji)
        }
        let dense = String(repeating: "e" + String(repeating: "\u{034f}", count: 60), count: 48)
        #expect(DraftReviewSheet.visible(dense[...]).utf8.count <= 512)
    }

    @Test func checkboxNamesAreReadableAndCopyKeepsTheActualScalars() async throws {
        let before = "AB", after = "A\u{200b}B"
        var copies = [String]()
        let review = try await ReviewHost(input: before, candidate: after, expectedEdits: 1,
                                          copyText: { copies.append($0); return true })
        defer { review.close() }
        _ = try await review.reading(after)
        // A hidden window may not instantiate the lazy scroll rows. Mount
        // the same row directly to inspect its independent accessibility stops.
        let sheet = DraftReviewSheet(input: before, result: after, monospaced: false, useAsInput: { _ in })
        let row = sheet.choice(review.review.edits[0], state: DraftReviewSession(review.review))
            .frame(width: 340).environment(\.accessibilityEnabled, true)
        let host = NSHostingView(rootView: row)
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        func checkbox(_ node: AnyObject) -> String? {
            if node.accessibilityRole?() == .checkBox { return node.accessibilityLabel?() }
            for child in node.accessibilityChildren?() ?? [] {
                if let label = checkbox(child as AnyObject) { return label }
            }
            return nil
        }
        let label = try #require(checkbox(host))
        #expect(label.contains("U+200B") && !label.contains("\u{200b}"))
        try #require(try review.send(8, "c", [.command, .shift]))
        try #require(try review.send(40, "k", .command))
        _ = try await review.reading(before)
        try #require(try review.send(8, "c", [.command, .shift]))
        #expect(copies == [after, before])
    }
}
