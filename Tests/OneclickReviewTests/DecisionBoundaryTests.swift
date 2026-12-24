import Foundation
import OneclickReview
import Testing

@Test func signedPricesKeepTheirSignWhenRetainingNumbers() async throws {
    for (old, new) in [
        ("-$12.34", "+$56.78"), ("−€ 32,11", "+€ 37,20"), ("-¥１２３", "+¥４５６"),
        ("−US$1,234.50", "+US$1,300.75"), ("-USD 18.25", "+USD 19.75"),
        ("+CHF\u{a0}1’250.40", "-CHF\u{a0}2’380.95"), ("-$4.00", "$5.00"),
        ("+£\u{202f}9.00", "£\u{202f}8.00")
    ] {
        let value = try await DraftReview.compare("A \(old) Z", "A \(new) Z")
        let review = try #require(value)
        #expect(review.edits.map(\.original) == [Substring(old)])
        #expect(review.edits.map(\.proposed) == [Substring(new)])
        #expect(review.edits.map(\.details) == [.number])
        let keep = Set(review.edits.filter { $0.details.contains(.number) }.map(\.id))
        #expect(review.preview(rejecting: keep).text == "A \(old) Z")
    }
}

@Test func longSharedEdgesLeaveSignedCurrencyPrefixesAttached() async throws {
    let edge = String(repeating: "周五 🍵\r\n", count: 100)
    for (old, new) in [("-$ 12.34", "+$ 56.78"), ("USD 12.34", "−USD 56.78"),
                       ("−US$ 12.34", "+US$ 56.78")] {
        let prefix = edge + "Balance "
        let value = try await DraftReview.compare(prefix + old + edge, prefix + new + edge)
        let review = try #require(value)
        #expect(review.edits.map(\.original) == [Substring(old)])
        #expect(review.edits.map(\.proposed) == [Substring(new)])
        #expect(review.edits.map(\.details) == [.number])
        #expect(review.preview().ranges == [NSRange(location: prefix.utf16.count, length: new.utf16.count)])
    }
}

@Test func currencyDoesNotCaptureOperatorsOrCrossLines() async throws {
    for (old, new) in [
        ("x-$12", "x+$34"), ("9-$12", "9+$34"), ("π-$12", "π+$34"), ("９-$12", "９+$34"),
        ("-$\n12", "+$\n34"), ("-$\r\n12", "+$\r\n34"), ("-USD\t12", "+USD\t34"),
        ("-usd 12", "+usd 34"), ("-SKU 12", "+SKU 34"), ("-E 12", "+E 34")
    ] {
        let value = try await DraftReview.compare(old, new)
        let review = try #require(value)
        #expect(review.edits.map(\.original) == ["-", "12"])
        #expect(review.edits.map(\.details) == [[], .number])
    }
    let value = try await DraftReview.compare("3E+3 + 2 at 2026-02-25", "5E-4 + 7 at 2027-03-04")
    let review = try #require(value)
    #expect(review.edits.map(\.original) == ["3E+3", "2", "2026-02-25"])
}

@Test func quotedDayPeriodsAndNearbyPricesRemainIndependent() async throws {
    for (left, right) in [("(", ")"), ("[", "]"), ("「", "」"), ("“", "”"), ("\"", "\"")] {
        let first = "a.m. 09:00", second = "p.m. 01:00"
        let original = "🍵 \(left)\(first)\(right) fee -$12.34"
        let revised = "🍵 \(left)\(second)\(right) fee +$56.78"
        let value = try await DraftReview.compare(original, revised)
        let review = try #require(value)
        #expect(review.edits.map(\.original) == [Substring(first), "-$12.34"])
        #expect(review.edits.map(\.details) == [.number, .number])
        #expect(review.preview(rejecting: [0]).text == "🍵 \(left)\(first)\(right) fee +$56.78")
        #expect(review.preview(rejecting: [1]).text == "🍵 \(left)\(second)\(right) fee -$12.34")
    }
}

@Test func aLeadingChangeCannotSplitGroupedDayPeriods() async throws {
    for count in [DraftReview.groupLimit / 2, DraftReview.groupLimit / 2 + 1] {
        let original = "Send title\n" + String(repeating: "上午 09:00 end\n", count: count)
        let revised = "Edit title\n" + String(repeating: "下午 01:00 end\n", count: count)
        let value = try await DraftReview.compare(original, revised)
        let review = try #require(value)
        #expect(review.grouped && review.edits.count == count + 1)
        let keep = Set(review.edits.indices.filter { $0.isMultiple(of: 2) })
        let preview = review.preview(rejecting: keep)
        var expected = "Send title\n"
        for i in 1...count {
            expected += keep.contains(i) ? "上午 09:00 end\n" : "下午 01:00 end\n"
        }
        #expect(preview.text.utf8.elementsEqual(expected.utf8))
        for (edit, range) in zip(review.edits, preview.ranges) {
            #expect(edit.line == edit.id + 1)
            let slice = keep.contains(edit.id) ? edit.original : edit.proposed
            #expect((preview.text as NSString).substring(with: range).utf8.elementsEqual(slice.utf8))
        }
    }
}
