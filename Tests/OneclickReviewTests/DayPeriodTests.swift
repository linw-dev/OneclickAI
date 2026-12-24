import Foundation
import OneclickReview
import Testing

@Test func reviewKeepsChangedDayPeriodsWithTheirClocks() async throws {
    for (before, after) in [
        ("上午 09:00", "下午 01:00"), ("上午9:00", "中午12:00"),
        ("早上 09:00", "晚上 10:00"), ("早上 09:00", "上午 10:00"),
        ("清晨 05:00", "凌晨 02:00"), ("上午 09:00+02:00", "下午 01:00+03:00"),
        ("周六上午 09:00", "周日下午 01:00"), ("上午９：００", "下午１：１５"),
        ("a.m. 09:00", "p.m. 01:00"), ("A.M.\t9:00", "p.m.\t1:00"),
        ("a.m\u{202f}9:00", "p.m\u{202f}1:00"), ("09:00 AM", "01:00 PM")
    ] {
        let value = try await DraftReview.compare(before, after)
        let review = try #require(value)
        #expect(review.edits.map(\.details) == [.number], "\(before) → \(after)")
        #expect(review.preview().text.utf8.elementsEqual(after.utf8))
        #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(before.utf8))
    }
}

@Test func reviewKeepsOtherChoicesIndependentOfTheTime() async throws {
    let lead = "🧭 Cafe\u{301}\r\n"
    let old = ["Send", "上午 09:00", "USD18.25", "https://old.invalid/a?q=1"]
    let new = ["Share", "下午 01:00", "USD19.75", "https://new.invalid/b?q=2"]
    func draft(_ parts: [String]) -> String {
        "\(lead)\(parts[0]) at \(parts[1]), pay \(parts[2]) via \(parts[3])\r\n"
    }
    let value = try await DraftReview.compare(draft(old), draft(new))
    let review = try #require(value)
    try #require(review.edits.count == old.count)
    #expect(review.edits.map(\.line) == [2, 2, 2, 2])
    #expect(review.edits.map(\.details) == [[], .number, .number, [.number, .link]])
    for mask in 0..<16 {
        let rejected = Set(old.indices.filter { mask & (1 << $0) != 0 })
        let selected = old.indices.map { rejected.contains($0) ? old[$0] : new[$0] }
        let preview = review.preview(rejecting: rejected)
        #expect(preview.text.utf8.elementsEqual(draft(selected).utf8))
        for (range, part) in zip(preview.ranges, selected) {
            #expect((preview.text as NSString).substring(with: range).utf8.elementsEqual(part.utf8))
        }
    }
}

@Test func reviewLeavesUnrelatedNumbersAndSeparateClocksAlone() async throws {
    for (before, after) in [
        ("上午 123", "下午 456"), ("上午 USD18.25", "下午 USD19.75"),
        ("上午 25:00", "下午 12:00"), ("上午 09:60", "下午 11:00"),
        ("上午\n09:00", "下午\n01:00"), ("上午 付款 09:00", "下午 付款 01:00"),
        ("09:00 上午 10:15", "01:00 下午 12:10"), ("log.a.m. 09:00", "log.p.m. 10:00"),
        ("09:00 a.m. 10:15", "01:00 p.m. 12:10"), ("data.m. 09:00", "step.m. 10:00")
    ] {
        let value = try await DraftReview.compare(before, after)
        let review = try #require(value)
        #expect(review.edits.count == 2, "\(before) → \(after)")
        #expect(review.preview().text.utf8.elementsEqual(after.utf8))
        #expect(review.preview(rejecting: [0, 1]).text.utf8.elementsEqual(before.utf8))
    }
}

@Test func reviewKeepsDayPeriodHandlingWithinTheExistingBudget() async throws {
    for count in [DraftReview.groupLimit / 2, DraftReview.groupLimit / 2 + 1] {
        let before = String(repeating: "上午 09:00 end\n", count: count)
        let after = String(repeating: "下午 01:00 end\n", count: count)
        let value = try await DraftReview.compare(before, after)
        let review = try #require(value)
        #expect(review.edits.count == count)
        #expect(review.grouped == (count * 2 > DraftReview.groupLimit))
        #expect(review.preview().text.utf8.elementsEqual(after.utf8))
        #expect(review.preview(rejecting: Set(review.edits.indices)).text.utf8.elementsEqual(before.utf8))
    }
}
