import Foundation
import OneclickReview
import Testing

@Test func namesRepeatedInParenthesesKeepEveryMixedChoice() async throws {
    let intro = "Owner: "
    let middle = " (Jia filed this report).\r\n"
        + String(repeating: "Check 🪴 and e\u{301} · 已归档\u{2028}", count: 400) + "Reviewer: "
    let tail = " (Noa follows up).\r\n"
    let old = intro + "Jia" + middle + "Noa" + tail
    let new = intro + "Vera" + middle + "Li" + tail
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    try #require(review.edits.count == 2)
    #expect(!review.grouped)
    #expect(review.edits.map(\.line) == [1, 402])
    #expect(review.edits.allSatisfy { $0.details.isEmpty })
    for mask in 0..<4 {
        let keep = Set([0, 1].filter { mask & (1 << $0) != 0 })
        let first = keep.contains(0) ? "Jia" : "Vera"
        let last = keep.contains(1) ? "Noa" : "Li"
        let preview = review.preview(rejecting: keep)
        #expect(preview.text.utf8.elementsEqual((intro + first + middle + last + tail).utf8))
        #expect(preview.ranges == [
            NSRange(location: intro.utf16.count, length: first.utf16.count),
            NSRange(location: (intro + first + middle).utf16.count, length: last.utf16.count)
        ])
    }
}

@Test func repeatedPhrasesKeepUnambiguousEnds() async throws {
    let middle = String(repeating: " called Sia", count: 600) + " called "
    let old = "Sia" + middle + "Sia", new = "Max" + middle + "Lin"
    for (a, b) in [(old, new), (new, old)] {
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        #expect(review.edits.map(\.original) == [a.prefix(3), a.suffix(3)])
        #expect(review.edits.map(\.proposed) == [b.prefix(3), b.suffix(3)])
        let mixed = String(b.prefix(3)) + middle + String(a.suffix(3))
        #expect(review.preview(rejecting: [1]).text.utf8.elementsEqual(mixed.utf8))
    }
}

@Test func repeatingPatternCanShiftWithoutAnImmediateMatch() async throws {
    let middle = String(repeating: "a b ", count: 1_049)
    let old = "d b " + middle + "a", new = "a b " + middle + "c"
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    // Both a pair of replacements and this deletion/insertion have two
    // decisions. Their mixed previews are different.
    #expect(review.edits.map(\.original) == ["d b ", ""])
    #expect(review.edits.map(\.proposed) == ["", " b c"])
    #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual((old + " b c").utf8))
    #expect(review.preview(rejecting: [1]).text.utf8.elementsEqual((middle + "a").utf8))
}

@Test func repeatedNamesDoNotSplitAMoveAcrossANumberedList() async throws {
    let gap = "\n2. Keep review notes " + String(repeating: "light text ", count: 250) + "\n3. "
    let rows = "\n4. Print the report " + String(repeating: "item ", count: 600) + "\n5. "
    let old = "1. Evie" + gap + "09:30" + rows + "Sam (Sam entered this case)."
    let new = "1. Team" + gap + "Evie" + rows + "Tom (Sam entered this case)."
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    #expect(review.edits.map(\.line) == [1, 5])
    #expect(review.edits.map(\.details) == [.number, []])
    let mixed = "1. Evie" + gap + "09:30" + rows + "Tom (Sam entered this case)."
    #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(mixed.utf8))
}

@Test func repeatedNamesPreserveDimensionBoundariesNextToCurrencyCodes() async throws {
    let gap = " 1 × 2 cm reviewed and archived. "
        + String(repeating: String(repeating: "S", count: 56) + " ", count: 85) + " team red green blue "
    let old = "Lead ABC (ABC) ABC" + gap + "USD 3 × 4 cm approved and filed."
    let new = "Lead ABC (ABC) USD" + gap + "ABC 3 × 4 cm approved and filed."
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    try #require(review.edits.count == 3)
    #expect(review.edits.map(\.details) == [.number, .number, .number])
    #expect(review.edits[1].original == "1 × 2 cm")
    #expect(review.edits[1].proposed == "3 × 4 cm")
    let mixed = "Lead ABC (ABC) USD" + gap + "ABC 1 × 2 cm approved and filed."
    #expect(review.preview(rejecting: [1]).text.utf8.elementsEqual(mixed.utf8))
}

@Test func mixedNameTimeAndLinkKeepOnlyTheMarkedFacts() async throws {
    let gap = "\r\n" + String(repeating: "Check item and project status.\r\n", count: 120)
    let intro = " (Jia wrote this note)."
    let old = "Lead Jia" + intro + gap + "Start meeting at 09:30 CET with the team." + gap
        + "Open the file at https://a.example.invalid/计划"
    let new = "Lead Ana" + intro + gap + "Start meeting at 11:00 CET with the team." + gap
        + "Open the file at https://b.example.invalid/归档"
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    #expect(review.edits.map(\.details) == [[], .number, .link])
    let mixed = "Lead Ana" + intro + gap + "Start meeting at 09:30 CET with the team." + gap
        + "Open the file at https://a.example.invalid/计划"
    #expect(review.preview(rejecting: [1, 2]).text.utf8.elementsEqual(mixed.utf8))
}
