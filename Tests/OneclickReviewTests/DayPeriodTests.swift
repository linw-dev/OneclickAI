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

@Test func reviewFlagsDayPeriodAfterAListNumberOrDate() async throws {
    for prefix in ["2026-12-25 ", "12/25 ", "会议 3 ", "08:00 ", "材料 １２\u{a0}"] {
        for clock in ["8点。", "8:15 集合", "8点半开会", " ８：４５。"] {
            let old = prefix + "上午" + clock, new = prefix + "下午" + clock
            let result = try await DraftReview.compare(old, new)
            let review = try #require(result)
            #expect(review.edits.map(\.details) == [.number], "\(old) → \(new)")
            let marked = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
            #expect(review.preview(rejecting: marked).text.utf8.elementsEqual(old.utf8))
        }
    }
}

@Test func reviewKeepsTheSecondClockWithItsOwnDayPeriod() async throws {
    for (lead, a, b) in [
        ("00:00 ", "上午8点", "下午2点"), ("21:30:15 ", "上午8点45分", "下午2点50分"),
        ("复核 17:15 ", "上午 09:30", "下午 01:40"), ("07:00 ", "下午2点开会", "上午9点开会")
    ] {
        let result = try await DraftReview.compare(lead + a, lead + b)
        let review = try #require(result)
        #expect(review.edits.map(\.details) == [.number], "\(a) → \(b)")
        #expect(review.preview(rejecting: [0]).text == lead + a)
        #expect(review.preview().text == lead + b)
    }
}

@Test func reviewKeepsThePrecedingNumberIndependentOfAChineseClock() async throws {
    for (left, right, gap, a, b) in [
        ("08:10", "09:45", " ", "上午8点", "下午3点"),
        ("2026-02-14", "2027-04-28", "  ", "上午8点", "下午8点"),
        ("12/27", "12/28", "\t", "上午九点", "下午三点"),
        ("小组 3", "小组 19", " ", "下午九点", "上午十一点"),
        ("编号 A23", "编号 B67", "　", "上午９：１５", "下午９：１５"),
        ("客人 29", "客人 21", " ", "上午8点15分", "下午2点45分")
    ] {
        func draft(_ label: String, _ clock: String) -> String { "👩🏽‍💻 Cafe\u{301}\r\n\(label)\(gap)\(clock)。" }
        let result = try await DraftReview.compare(draft(left, a), draft(right, b))
        let review = try #require(result)
        let message: Comment = "\(left) \(a) → \(right) \(b)"
        try #require(review.edits.map(\.details) == [.number, .number], message)
        #expect(review.edits.map(\.line) == [2, 2])
        for mask in 0..<4 {
            let keep = Set([0, 1].filter { mask & (1 << $0) != 0 })
            let expected = draft(keep.contains(0) ? left : right, keep.contains(1) ? a : b)
            let preview = review.preview(rejecting: keep)
            #expect(preview.text.utf8.elementsEqual(expected.utf8), message)
            for (edit, range) in zip(review.edits, preview.ranges) {
                let selected = keep.contains(edit.id) ? edit.original : edit.proposed
                #expect((preview.text as NSString).substring(with: range).utf8.elementsEqual(selected.utf8))
            }
        }
    }
}

@Test func reviewAvoidsAmbiguousPeriodChangesAfterANumber() async throws {
    for (old, new) in [
        ("9:30 AM 11:00", "9:30 PM 11:00"), ("会议 3 上午8点心", "会议 3 下午8点心"),
        ("会议 3 上午25点", "会议 3 下午25点"), ("会议 3 上午8点击", "会议 3 下午8点击"),
        ("会议 3 上午\n8:00", "会议 3 下午\n8:00"), ("会议 3 上午任务", "会议 3 下午任务"),
        ("2026-12-25 上午8:00.txt", "2026-12-25 下午8:00.txt"), ("12/25 上午8点半导体", "12/25 下午8点半导体")
    ] {
        let result = try await DraftReview.compare(old, new)
        let review = try #require(result)
        #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(old) → \(new)")
    }
    let compared = try await DraftReview.compare("08:20 上午8:00.txt", "08:20 下午2:00.txt")
    let review = try #require(compared)
    #expect(review.edits.map(\.details) == [[], .number])
}
