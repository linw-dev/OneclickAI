import Foundation
import OneclickReview
import Testing

private func singleDecision(_ lhs: String, _ rhs: String) async throws {
    let edge = String(repeating: "📌 e\u{301}\r\n记录 ", count: 64)
    for (lead, end) in [("", ""), (edge + "A ", " Z\r\n" + edge)] {
        for (old, new) in [(lhs, rhs), (rhs, lhs)] {
            let original = lead + old + end, proposal = lead + new + end
            let result = try await DraftReview.compare(original, proposal)
            let review = try #require(result)
            #expect(review.edits.map(\.details) == [.number], "\(old) → \(new)")
            let ids = Set(review.edits.filter { $0.details.contains(.number) }.map(\.id))
            #expect(review.preview(rejecting: ids).text.utf8.elementsEqual(original.utf8))
            #expect(review.preview().text.utf8.elementsEqual(proposal.utf8))
        }
    }
}

@Test func calendarFieldsWithExplicitLabelsStayTogether() async throws {
    for (a, b) in [
        ("2026 年 12 月 24 日", "2027 年 11 月 23 日"),
        ("2026年 12月 24日", "2027年 11月 23日"),
        ("2026 年 12 月 24 日", "2027 年 12 月 25 日"),
        ("12 月 24 日", "11 月 23 日"), ("2026 年 1 月", "2027 年 2 月"),
        ("２０２６ 年 １２ 月 ２４ 日", "２０２７ 年 １１ 月 ２３ 日"),
        ("2026 年 11 月 12 日", "2027 年 12 月 11 日"),
        ("请于2026 年 11 月 12 日", "请于2027 年 12 月 11 日")
    ] { try await singleDecision(a, b) }
}

@Test func explicitDayPeriodsStayWithHoursBeforeScheduleText() async throws {
    for (a, b) in [
        ("上午9点开会", "下午2点开会"), ("上午9点后", "下午2点后"),
        ("早上 8 时前", "晚上 7 时前"), ("上午９點開會", "下午２點開會"),
        ("下午3点出发", "上午8点出发"), ("上午9点见", "下午2点见"), ("上午9点集合", "下午2点集合")
    ] { try await singleDecision(a, b) }
}

@Test func unbrokenThousandLengthUnitsStayWithReadings() async throws {
    for (a, b) in [
        ("2 千米", "2.2 千码"), ("3千米", "4千碼"), ("1.5 千英里", "2.4 千米"),
        ("10 千英尺", "20 千英里"), ("3 千公尺", "4 千海里")
    ] { try await singleDecision(a, b) }
}

@Test func ordinaryWordsAndSeparateFieldsStayIndependent() async throws {
    for (a, b, gap, c, d) in [
        ("2026", "2027", " 年 ", "12 名", "11 名"), ("2026", "2027", " 年 ", "3 月薪", "4 月薪"),
        ("12", "11", " 月 ", "23 日元", "24 日元"), ("12", "11", " 月 ", "23 日报", "24 日报"),
        ("3", "4", " 年 ", "5 月", "6 月"), ("2026", "2027", " 年\n", "12 月", "11 月"),
        ("SKU2026", "SKU2027", " 年 ", "10 月", "11 月"), ("ID_11", "ID_12", " 月 ", "23 日", "24 日"),
        ("3.11", "4.12", " 月 ", "23 日", "24 日"), ("上午", "下午", " ", "9点见闻", "2点见闻"),
        ("上午", "下午", " ", "9点前缀", "2点前缀"),
        ("11", "10", " 月\t", "23 日", "24 日"), ("8", "9", " 月 ", "33 日", "35 日"),
        ("上午", "下午", " ", "9点心", "2点心"), ("上午", "下午", " ", "9点击", "2点击"),
        ("上午", "下午", "\n", "9点开会", "2点开会"), ("上午", "下午", " ", "29点后", "32点后"),
        ("3", "5", " 千 ", "米", "码"), ("3", "5", " 千", "米粉", "码头"),
        ("3", "5", " 千", "克", "伏"), ("3", "5", " 千\n", "米", "码")
    ] {
        let result = try await DraftReview.compare(a + gap + c, b + gap + d)
        let review = try #require(result)
        #expect(review.preview(rejecting: [0]).text == a + gap + d)
        #expect(review.preview(rejecting: [1]).text == b + gap + c)
    }
}

@Test func tableColumnsKeepSeparateLengthChoices() async throws {
    for gap in ["|", "｜", "，", " 至 "] {
        let value = try await DraftReview.compare("3 千米" + gap + "5 千码", "4 千码" + gap + "6 千米")
        let review = try #require(value)
        #expect(review.edits.map(\.details) == [.number, .number])
        #expect(review.preview(rejecting: [0]).text == "3 千米" + gap + "6 千米")
        #expect(review.preview(rejecting: [1]).text == "4 千码" + gap + "5 千码")
    }
}

@Test func aDateClockVerbAndDistanceCanBeChosenSeparately() async throws {
    let old = ["2026 年 12 月 24 日", "上午9点", "开会", "2 千米"]
    let new = ["2027 年 11 月 23 日", "下午2点", "出发", "2.2 千码"]
    func draft(_ p: [String]) -> String { "📅 e\u{301}\r\n\(p[0])\(p[1])\(p[2])，距会场 \(p[3])。" }
    let value = try await DraftReview.compare(draft(old), draft(new))
    let review = try #require(value)
    try #require(review.edits.count == old.count)
    #expect(review.edits.map(\.line) == [2, 2, 2, 2])
    #expect(review.edits.map(\.details) == [.number, .number, [], .number])
    for mask in 0..<16 {
        let ids = Set(old.indices.filter { mask & (1 << $0) != 0 })
        let preview = review.preview(rejecting: ids)
        let chosen = old.indices.map { ids.contains($0) ? old[$0] : new[$0] }
        #expect(preview.text.utf8.elementsEqual(draft(chosen).utf8))
        for edit in review.edits {
            let slice = ids.contains(edit.id) ? edit.original : edit.proposed
            #expect((preview.text as NSString).substring(with: preview.ranges[edit.id]).utf8.elementsEqual(slice.utf8))
        }
    }
}

@Test func inlineClocksAndActionsBeforeASharedObjectCanBeChosenSeparately() async throws {
    let edge = String(repeating: "📌 Cafe\u{301}\r\n", count: 16)
    for (lead, a, b, gap, old, new, tail) in [
        ("明天 ", "15:00", "16:00", " ", "发", "交", "稿。"),
        ("明早 ", "9:00", "10:00", " ", "交", "提交", "文稿。"),
        ("今天 ", "09:45", "3:15", " ", "上传", "传", "文件。"),
        ("請在 ", "9:05", "10:30", "\u{a0}", "發送", "分享", "文件。"),
        ("At ", "09:30", "0:30", "\u{202f}", "send", "share", " the draft."),
        ("Tomorrow by ", "9:00", "23:59", " ", "review", "submit", " our notes.")
    ] {
        func draft(_ time: String, _ verb: String) -> String { edge + lead + time + gap + verb + tail }
        let result = try await DraftReview.compare(draft(a, old), draft(b, new))
        let review = try #require(result)
        try #require(review.edits.map(\.details) == [.number, []])
        #expect(review.edits.map(\.line) == [17, 17])
        for ids: Set<Int> in [[], [0], [1], [0, 1]] {
            let preview = review.preview(rejecting: ids)
            let time = ids.contains(0) ? a : b, verb = ids.contains(1) ? old : new
            #expect(preview.text.utf8.elementsEqual(draft(time, verb).utf8))
            #expect(preview.ranges.map { (preview.text as NSString).substring(with: $0) } == [time, verb])
        }
    }
}

@Test func keepingBothClocksCanKeepBothNewVerbs() async throws {
    func draft(_ time: String, _ send: String, _ action: String) -> String {
        "Session 0-0\n\(send) the draft at \(time).\n明天 \(time) \(action)稿。"
    }
    let result = try await DraftReview.compare(draft("15:00", "Send", "发"), draft("16:00", "Share", "交"))
    let review = try #require(result)
    #expect(review.edits.map(\.details) == [[], .number, .number, []])
    #expect(review.preview(rejecting: [1, 2]).text == draft("15:00", "Share", "交"))
}

@Test func ambiguousClockLabelsAndTaskSwapsStayTogether() async throws {
    for (a, b) in [
        ("At 9:00 London time.", "At 10:30 Tokyo time."), ("明天 15:00 北京时间。", "明天 16:00 东京时间。"),
        ("At 24:00 send the draft.", "At 23:00 share the draft."),
        ("At +15:00 send the draft.", "At +16:00 share the draft."),
        ("明天 15:00 发 3 篇稿。", "明天 16:00 交 4 篇稿。"),
        ("明天 14:22 審核!", "明天 6:56 审核!"),
        ("明天 9:00 发送时间。", "明天 10:00 提交时间。"), ("明天 9:00 发件日期。", "明天 10:00 交件日期。"),
        ("明天 9:00 发城镇。", "明天 10:00 交城镇。"), ("At 9:00 check time.", "At 10:00 review time."),
        ("At 9:00 check time zone.", "At 10:00 review time zone."),
        ("15:00 send the draft.", "16:00 share the draft.")
    ] { try await singleDecision(a, b) }
    let old = "At 15:00 send the draft.\n17:00 share the draft."
    let new = "At 16:00 share the draft.\n18:00 send the draft."
    let result = try await DraftReview.compare(old, new)
    let review = try #require(result)
    #expect(review.edits.map(\.details) == [.number, .number])
    #expect(review.preview(rejecting: [0, 1]).text == old)
}

@Test func splittingAnInlineClockDoesNotForceGrouping() async throws {
    let rows = DraftReview.groupLimit - 1
    let a = String(repeating: "Keep a.\n", count: rows) + "At 15:00 send the draft."
    let b = String(repeating: "Keep b.\n", count: rows) + "At 16:00 share the draft."
    let result = try await DraftReview.compare(a, b)
    let review = try #require(result)
    #expect(!review.grouped)
    #expect(review.edits.count == DraftReview.groupLimit)
    #expect(review.edits.last?.original == "15:00 send")
}
