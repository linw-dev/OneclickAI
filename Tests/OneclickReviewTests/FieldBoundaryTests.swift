import Foundation
import OneclickReview
import Testing

private func checkFields(_ old: [String], _ new: [String], separatedBy separator: String) async throws -> DraftReview {
    let before = old.joined(separator: separator), after = new.joined(separator: separator)
    let comparison = try await DraftReview.compare(before, after)
    let review = try #require(comparison)
    try #require(review.edits.count == old.count)
    for mask in 0..<(1 << old.count) {
        let keep = Set(old.indices.filter { mask & (1 << $0) != 0 })
        let preview = review.preview(rejecting: keep)
        let expected = old.indices.map { keep.contains($0) ? old[$0] : new[$0] }.joined(separator: separator)
        #expect(preview.text.utf8.elementsEqual(expected.utf8))
        for edit in review.edits {
            let chosen = keep.contains(edit.id) ? edit.original : edit.proposed
            let text = (preview.text as NSString).substring(with: preview.ranges[edit.id])
            #expect(text.utf8.elementsEqual(chosen.utf8))
        }
    }
    return review
}

@Test func valuesOnAdjacentLinesRemainIndependent() async throws {
    for separator in ["\n", "\r", "\r\n", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}", "\r\n\r\n"] {
        let old = ["Hello", "15:00", "20°C", "https://one.invalid/初稿"]
        let new = ["Welcome", "16:30", "68°F", "https://two.invalid/提议"]
        let review = try await checkFields(old, new, separatedBy: separator)
        #expect(review.edits.map(\.line) == old.indices.map { 1 + $0 * separator.count })
        #expect(review.edits.map(\.details) == [[], .number, .number, .link])
    }
}

@Test func exchangedClocksAndAmountsStayInTheirOwnRowsOrColumns() async throws {
    for gap in ["\n", "\t", "\r\n", "\t \t"] {
        for pair in [["15:00", "16:30"], ["3 千米", "4 千码"], ["US$ 12.34", "CA$ 56.78"]] {
            let review = try await checkFields(pair, Array(pair.reversed()), separatedBy: gap)
            #expect(review.edits.map(\.details) == [.number, .number])
        }
        let clocks = try await checkFields(["15:00", "上午9点30分"], ["16:30", "下午2点45分"], separatedBy: gap)
        #expect(clocks.edits.map(\.details) == [.number, .number])
    }
}

@Test func adjacentLinksCanBeKeptSeparately() async throws {
    for gap in [" ", "  ", "\u{a0}", "\n", " \r\n ", "\t"] {
        let old = ["https://one.invalid/guide", "http://two.invalid/文档"]
        let new = ["https://three.invalid/read", "https://four.invalid/说明"]
        let review = try await checkFields(old, new, separatedBy: gap)
        #expect(review.edits.map(\.details) == [.link, .link])
    }
}

@Test func movingWhitespaceDoesNotFlagAnUnchangedNumberOrLink() async throws {
    for text in ["15:00", "https://one.invalid/草稿", "👩🏽‍💻", "3 千米"] {
        for gap in ["\r\n", "\t", "\u{2028}"] {
            let before = "A " + text + gap + "B", after = "A" + gap + text + " B"
            let comparison = try await DraftReview.compare(before, after)
            let review = try #require(comparison)
            #expect(review.edits.allSatisfy { $0.details.isEmpty && $0.original.allSatisfy(\.isWhitespace)
                && $0.proposed.allSatisfy(\.isWhitespace) })
            #expect(review.preview(rejecting: Set(review.edits.indices)).text == before)
            #expect(review.preview().text == after)
        }
    }
}

@Test func tabsInsideAValueNeedNotCreateSeparateChanges() async throws {
    for (a, b) in [("AM\t09:00", "PM\t01:00"), ("USD\t12", "EUR\t30"), ("12\tkg", "28\tlb"),
                   ("Hello\t3 千米", "Welcome\t4 千码")] {
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        #expect(review.edits.map(\.details) == [.number])
        #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(a.utf8))
    }
}

@Test func groupingOnlyCombinesCompleteRowsOfReadings() async throws {
    for count in [255, 256, 257, 258, 320, 512, 1_000] {
        let before = Array(repeating: "20°C", count: count).joined(separator: "\n")
        let after = Array(repeating: "68°F", count: count).joined(separator: "\n")
        let comparison = try await DraftReview.compare(before, after)
        let review = try #require(comparison)
        #expect(review.edits.count <= DraftReview.groupLimit)
        let even = Set(review.edits.indices.filter { $0.isMultiple(of: 2) })
        let rows = review.preview(rejecting: even).text.split(separator: "\n")
        #expect(rows.count == count)
        #expect(rows.allSatisfy { $0 == "20°C" || $0 == "68°F" })
        if count <= 258 || review.edits.count > 1 {
            #expect(rows.contains("20°C") && rows.contains("68°F"))
        } else {
            #expect(review.grouped)
        }
    }
}
