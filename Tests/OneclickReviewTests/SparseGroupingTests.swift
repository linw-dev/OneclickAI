import Foundation
import OneclickReview
import Testing

@Test func sparseCurrencyPrefixesKeepTheDimensionDecision() async throws {
    let notes = String(repeating: "manufacturing_tolerance_and_material_specification ", count: 84)
    let gap = " 1 x 2 cm confirmed in our estimates. " + notes + " team red green blue "
    let old = "ABC" + gap + "USD 3 x 4 cm"
    let new = "USD" + gap + "ABC 3 x 4 cm"
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    try #require(review.edits.count == 3)
    #expect(review.edits.map(\.details) == [.number, .number, .number])
    #expect(review.edits[1].original == "1 x 2 cm")
    #expect(review.edits[1].proposed == "3 x 4 cm")
    #expect(review.preview(rejecting: [1]).text == "USD" + gap + "ABC 1 x 2 cm")
}

@Test func numberedTaskMovingAcrossAClockStaysAtomic() async throws {
    for nl in ["\n", "\r\n", "\u{2028}"] {
        let body = "Check printed proofs and archives " + String(repeating: "light text ", count: 380)
        let gap = nl + "2. " + body + nl + "3. "
        let old = "1. Evie" + gap + "09:30", new = "1. Team" + gap + "Evie"
        let value = try await DraftReview.compare(old, new)
        let review = try #require(value)
        #expect(review.edits.map(\.line) == [1])
        #expect(review.edits.map(\.details) == [.number])
        #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(old.utf8))
        #expect(review.preview().text.utf8.elementsEqual(new.utf8))
    }
}

// A nonbreaking indent prevents trimming the common suffix. The entire
// draft is large, but a single value still moves within a short sentence.
private let sparseTail = "\u{a0}[final]\n\u{a0}"
    + String(repeating: "Reviewed wording and dates before sending.\n", count: 101)

private func checkSparseMove(_ a: String, _ b: String, mark: ReviewDetails) async throws {
    let gap = " / Coordination with regional supervisors and the infrastructure team "
        + "regarding the last round of interviews for our policy review / "
    let old = a + gap + b + sparseTail, new = b + gap + a + sparseTail
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    #expect(review.edits.map(\.details) == [mark])
    #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(old.utf8))
    #expect(review.preview().text.utf8.elementsEqual(new.utf8))
}

@Test func movedClockInALongDraftStaysAtomic() async throws {
    try await checkSparseMove("London", "09:30", mark: .number)
}

@Test func movedPriceInALongDraftStaysAtomic() async throws {
    try await checkSparseMove("$12", "$TBD", mark: .number)
}

@Test func movedLinkInALongDraftStaysAtomic() async throws {
    try await checkSparseMove("https://a.example.invalid", "Paris", mark: .link)
}

@Test func rotatingScheduleKeepsWholeTaskRanges() async throws {
    let first = "\u{a0}[final]\n08:20 Prepare monthly report "
        + String(repeating: "with supporting documents ", count: 6) + "today\n08:30 Send the summary to "
    let second = "\u{a0}[final]\n08:40 Collect weekly report "
        + String(repeating: "with updated sources ", count: 7) + "today\n08:50 Send the summary to "
    func draft(_ a: String, _ b: String, _ c: String) -> String {
        "08:10 Send the summary to " + a + first + b + second + c + sparseTail
    }
    let value = try await DraftReview.compare(draft("Amy", "Dan", "Rob"), draft("Dan", "Rob", "Amy"))
    let review = try #require(value)
    #expect(review.edits.map(\.line) == [1, 3, 5])
    #expect(review.edits.map { String($0.original) } == ["Amy", "Dan", "Rob"].map {
        "Send the summary to " + $0 + "\u{a0}[final]"
    })
    #expect(review.preview(rejecting: [1]).text.utf8.elementsEqual(draft("Dan", "Dan", "Amy").utf8))
}

@Test func unchangedValueBetweenNamesCanTieTheirDecisionsTogether() async throws {
    for fact in ["09:30", "£154", "￥９９", "X-4532", "https://a.invalid/join"] {
        let gap = " reserved the room for the first planning session at \(fact). "
            + "The final copy of the minutes and all attachments will be sent to "
        let old = "Noa" + gap + "Lee" + sparseTail
        let new = "Lee" + gap + "Noa" + sparseTail
        let value = try await DraftReview.compare(old, new)
        let review = try #require(value)
        // The value itself was not edited.
        #expect(review.edits.map(\.details) == [[]])
        #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(old.utf8))
        #expect(review.preview().text.utf8.elementsEqual(new.utf8))
    }
}

@Test func movingALinkPreservesItsIdentityAcrossSentencePunctuation() async throws {
    let link = "https://a.example.invalid/登记"
    let gap = " see the updated visitor information and the registration procedure "
        + "for the next planning meeting at our new venue in "
    for (start, end) in [(",", "."), (".", ","), ("", "."), (".", "")] {
        let old = link + start + gap + "London" + sparseTail
        let new = "London" + gap + link + end + sparseTail
        let value = try await DraftReview.compare(old, new)
        let review = try #require(value)
        #expect(review.edits.map(\.details) == [.link])
        #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(old.utf8))
        #expect(review.preview().text.utf8.elementsEqual(new.utf8))
    }
}

@Test func newTimeAndDestinationInALongDraftRemainIndependent() async throws {
    let gap = " departure after closing remarks and a short break for refreshments. "
        + "Our next stop will be the main office in "
    let old = "09:30" + gap + "Paris" + sparseTail
    let new = "16:45" + gap + "London" + sparseTail
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    #expect(review.edits.map(\.details) == [.number, []])
    #expect(review.preview(rejecting: [0]).text == "09:30" + gap + "London" + sparseTail)
    #expect(review.preview(rejecting: [1]).text == "16:45" + gap + "Paris" + sparseTail)
}

@Test func changingTwoClocksKeepsBothChoices() async throws {
    let gap = " departure after the morning session and a break to visit the nearby gallery. "
        + "The group returns to the hotel by "
    let old = "09:30" + gap + "17:20" + sparseTail
    let new = "12:30" + gap + "18:10" + sparseTail
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    #expect(review.edits.map(\.details) == [.number, .number])
    #expect(review.preview(rejecting: [0]).text == "09:30" + gap + "18:10" + sparseTail)
    #expect(review.preview(rejecting: [1]).text == "12:30" + gap + "17:20" + sparseTail)
}
