import Foundation
import OneclickReview
import Testing

private func expectOneValue(_ a: String, _ b: String) async throws {
    let edge = String(repeating: "报价 🧭 e\u{301}\r\n", count: 60)
    for (left, right) in [("", ""), (edge + "A ", " Z\n" + edge)] {
        for (old, new) in [(a, b), (b, a)] {
            let original = left + old + right, proposed = left + new + right
            let result = try await DraftReview.compare(original, proposed)
            let review = try #require(result)
            #expect(review.edits.map(\.details) == [.number], "\(old) → \(new)")
            let ids = Set(review.edits.filter { $0.details.contains(.number) }.map(\.id))
            #expect(review.preview(rejecting: ids).text.utf8.elementsEqual(original.utf8))
            #expect(review.preview().text.utf8.elementsEqual(proposed.utf8))
        }
    }
}

@Test func changingCurrencyLabelsStayWithTheirAmounts() async throws {
    for (a, b) in [
        ("US$ 12.45", "CA$ 23.56"), ("−US$ 123.60", "+CA$ 98.75"),
        ("US$\u{a0}12.45", "HK$\u{a0}23.56"), ("AU$\u{202f}3.85", "NZ$\u{202f}4.60"),
        ("1.2 万美元", "2.6 万欧元"), ("3亿日元", "2亿港元"), ("1 万 美元", "2 万 英镑"),
        ("US$ 12.15", "$ 14.25"), ("US$\u{a0}12.15", "CA$ 14.25"), ("R$ 22.30", "A$ 18.55")
    ] { try await expectOneValue(a, b) }
}

@Test func changingUnitsStayWithTheirReadings() async throws {
    for (a, b) in [
        ("20°C", "68°F"), ("−40.0 °C", "12.5 °F"), ("17 ° C", "62.6 ° F"),
        ("１０\u{a0}°C", "５０\u{a0}°F"), ("12 km/h", "3.3 m/s"),
        ("8 m/s", "29 km/h"), ("12 km/h", "0.2 km/min"), ("10.5 mg/mL", "1.05 g/dL"),
        ("30 °C", "42°F"), ("12 ° C", "34°F"), ("12 km / h", "3 m / s"), ("12 mg/mL", "2 μg/L")
    ] { try await expectOneValue(a, b) }
}

@Test func changingChineseClocksKeepTheDayPeriodAndAllTheirDigits() async throws {
    for (a, b) in [
        ("上午9点30分", "下午2点45分"), ("上午 9 点 30 分", "下午 2 点 45 分"),
        ("上午9点30分", "下午9点45分"), ("上午9点30分", "下午2点30分"),
        ("上午9点", "下午3点"), ("上午9时", "下午3时"), ("下午2点半", "上午9点半"),
        ("9点30分", "10点15分"), ("9时30分", "10时15分"), ("09 时 30 分", "10 时 15 分"),
        ("09时30分10秒", "10时15分12秒"), ("09时30分10秒", "10时30分12秒"),
        ("０９時３０分", "１０時１５分"), ("上午９點３０分", "下午１點１５分"),
        ("上午9点半", "下午2点整"), ("上午9点半", "下午2点"), ("上午9点", "下午2点30分"),
        ("上午9点半", "下午9点30分"), ("周六9点15分", "周日10点45分")
    ] { try await expectOneValue(a, b) }
}

@Test func repeatedDigitsCanMoveBetweenHourMinuteAndSecondFields() async throws {
    for (a, b) in [
        ("上午09点30分00秒", "下午10点15分30秒"),
        ("上午05点10分05秒", "下午10点05分05秒"),
        ("上午05点10分05秒", "下午10点05分10秒"),
        ("09 时 30 分 00 秒", "10 时 15 分 30 秒")
    ] { try await expectOneValue(a, b) }
}

@Test func unrelatedValuesStaySelectableAroundStructuredValues() async throws {
    for (a, b, gap, c, d) in [
        ("上午", "下午", "\n", "9点", "3点"), ("上午", "下午", " ", "50点", "60点"),
        ("上午", "下午", " ", "9点心", "3点心"), ("1", "2", " 点\n", "10分", "25分"),
        ("3", "4", " 时\t", "20分", "35分"), ("3", "4", " 时 ", "20 条", "25 条"),
        ("9", "10", " 点 ", "65 分", "15 分"), ("4", "5", " 点 ", "20 元", "35 元"),
        ("3", "5", "° ", "Case", "Folder"), ("3", "5", "°\n", "C", "F"),
        ("3", "5", "°\t", "C", "F"), ("US", "CA", "$\n", "12", "34"),
        ("first", "second", "$ ", "12", "34"), ("1", "2", " / ", "kg", "lb"),
        ("AB", "CD", "$ ", "12", "34"), ("ID", "OK", "$ ", "12", "34"),
        ("xUS", "yCA", "$ ", "12", "34"), ("x-US", "x+CA", "$ ", "12", "34"),
        ("3", "5", "° ", "CΔ", "FΔ"), ("3", "5", "° ", "Cé", "Fè"),
        ("3 km", "5 m", "/", "book", "memo"), ("5", "6", " 千人 ", "开会", "到场")
    ] {
        let result = try await DraftReview.compare(a + gap + c, b + gap + d)
        let review = try #require(result)
        #expect(review.preview(rejecting: [0]).text == a + gap + d)
        #expect(review.preview(rejecting: [1]).text == b + gap + c)
    }
}

@Test func changingNearbyValuesCanStillBeChosenIndependently() async throws {
    let before = ["上午9点30分", "US$ 12.45", "10 °C", "12 km/h", "https://old.invalid/a"]
    let after = ["下午2点45分", "CA$ 23.56", "50 °F", "3.3 m/s", "https://new.invalid/b"]
    func draft(_ parts: [String]) -> String {
        "🧭 e\u{301}\r\n于\(parts[0])付款 \(parts[1])，温度 \(parts[2])，速度 \(parts[3])。详情 \(parts[4])"
    }
    let result = try await DraftReview.compare(draft(before), draft(after))
    let review = try #require(result)
    try #require(review.edits.count == 5)
    #expect(review.edits.map(\.details) == [.number, .number, .number, .number, .link])
    for mask in 0..<32 {
        let ids = Set(before.indices.filter { mask & (1 << $0) != 0 })
        let preview = review.preview(rejecting: ids)
        let expected = before.indices.map { ids.contains($0) ? before[$0] : after[$0] }
        #expect(preview.text.utf8.elementsEqual(draft(expected).utf8))
        for edit in review.edits {
            let chosen = ids.contains(edit.id) ? edit.original : edit.proposed
            #expect((preview.text as NSString).substring(with: preview.ranges[edit.id]).utf8.elementsEqual(chosen.utf8))
        }
    }
}

@Test func groupedChineseClocksRemainSelectableAsWholeValues() async throws {
    for count in [DraftReview.groupLimit / 3, DraftReview.groupLimit / 3 + 1] {
        let old = "上午9点30分 end\n", new = "下午2点45分 end\n"
        let result = try await DraftReview.compare(String(repeating: old, count: count),
                                                   String(repeating: new, count: count))
        let review = try #require(result)
        try #require(review.edits.count == count)
        #expect(review.grouped == (3 * count > DraftReview.groupLimit))
        #expect(review.edits.map(\.line) == Array(1...count))
        let ids = Set(review.edits.indices.filter { $0.isMultiple(of: 2) })
        let expected = review.edits.indices.map { ids.contains($0) ? old : new }.joined()
        #expect(review.preview(rejecting: ids).text.utf8.elementsEqual(expected.utf8))
    }
}

@Test func prefixCurrenciesAndRatesStayWithTheirDigits() async throws {
    for gap in ["", " ", "\t", "\t\t", "\u{a0}", " \t "] {
        for (a, b) in [("美元", "欧元"), ("加元", "港元"), ("歐元", "韓元"), ("人民幣", "港幣"), ("US$", "CA$")] {
            try await expectOneValue(a + gap + "12.30", b + gap + "29.45")
        }
        try await expectOneValue("20" + gap + "°C", "68" + gap + "°F")
        try await expectOneValue("25" + gap + "千英里", "35" + gap + "千英尺")
        try await expectOneValue("20" + gap + "mg/mL", "25" + gap + "g/L")
    }
    for (a, b) in [("5°C/h", "25°F/min"), ("5 ° C / h", "25 ° F / min"), ("5°C/h", "25°C/s")] {
        try await expectOneValue(a, b)
    }
}

@Test func aClockDateOrCodeBeforeATabIsNotAQuantity() async throws {
    for (a, b) in [("09:00", "10:15"), ("2027-01-01", "2027-02-01"), ("SKU20", "SKU24")] {
        let value = try await DraftReview.compare(a + "\t°C", b + "\t°F")
        let review = try #require(value)
        #expect(review.edits.map(\.details) == [.number, []])
        #expect(review.preview(rejecting: [0]).text == a + "\t°F")
        #expect(review.preview(rejecting: [1]).text == b + "\t°C")
    }
}

@Test func changingClockOffsetsAndDatesStayWithTheirTimestamps() async throws {
    for (a, b) in [
        ("09:30 UTC+03:00", "16:00 UTC-05:30"), ("7:00 GMT+1", "18:30 GMT-5"),
        ("09:30:01\u{a0}utc+0230", "14:34:30\u{a0}utc+0545"),
        ("AM09:15", "PM02:45"), ("11:40 a.m. Pacific", "3:05 p.m. Eastern"),
        ("2026-10-13T10:00:00.250+01:00", "2027-10-03T10:00:00.250-02:00"),
        ("2026-05-07T11:15Z", "2027-02-04T11:15+02:00"),
        ("下午三点半（15:30）", "上午十点整（10:00）"), ("上午9点至11点", "下午2点至4点"),
        ("09:00–11:30", "14:15–16:45")
    ] { try await expectOneValue(a, b) }
}

@Test func namedMonthsWeekdaysAndSpacedDatesStayIntact() async throws {
    for (a, b) in [
        ("December 24, 2026", "March 24, 2027"), ("14 May 2026", "23 May 2028"),
        ("Dec. 31, 2026", "Oct. 18, 2027"), ("24th September 2026", "26th November 2026"),
        ("Mon, 1st June 2026", "Fri, 4th June 2027"),
        ("Tuesday, 12th May 2026", "Friday, 24th September 2027"),
        ("2026 / 12 / 24", "2027 / 11 / 23"), ("24 / 12 / 2026", "16 / 10 / 2027"),
        ("12\u{202f}/\u{202f}24 / 2026", "11\u{202f}/\u{202f}23 / 2027")
    ] { try await expectOneValue(a, b) }
}

@Test func changingRatesStayWithTheirAmounts() async throws {
    for (a, b) in [
        ("£85 per hour", "$650 per day"), ("¥3/km", "$2/mi"), ("USD12.40 / hour", "EUR51.67 / day"),
        ("8.2 万元", "14.6 万美元"), ("12 億元", "30 億新臺幣"), ("8.2万元", "14.6万人民币"),
        ("10 MB/s", "64 KB/min"), ("120 KiB / s", "64 MiB / h"), ("−10.4 °C/h", "+20.1 °F/min"),
        ("£1 050 325.75", "£2 050 333.75"), ("CHF 23 050 300,40", "CHF 99 050 203,40"),
        ("200 元 38 分", "280 元 65 分")
    ] { try await expectOneValue(a, b) }
}

@Test func aChangedNumberDoesNotInheritAnotherVersionOrOrderSuffix() async throws {
    for (a, b) in [
        ("v1.3.0", "v2.0.1"), ("V12.0", "V14.4"), ("SKU-122-A", "SKU-516-D"),
        ("PO-36-AC", "SO-47-MK"), ("SKU-12345678-AB", "SKU-98765432-YZ")
    ] { try await expectOneValue(a, b) }
}

@Test func aRateKeepsItsPriceOrQuantityWithItsDenominator() async throws {
    for (a, b) in [
        ("3.6 L/min", "255 L/h"), ("6.2 m³/h", "115 L/min"), ("25 µL/s", "1.5 mL/min"),
        ("0.3 ft³/s", "12 m³/h"), ("10 千米/小时", "9 米/秒"), ("3 升/分钟", "250 毫升/小时"),
        ("6.5 kWh/day", "350 Wh/hour"), ("£3.80/kg", "£5.25/item"), ("€42/hour", "€125/session"),
        ("¥18/天", "¥35/场"), ("45 元/小时", "32 元/次"), ("45 元 ／ 小时", "32 元 ／ 次"),
        ("9 € / day", "18 € / night"), ("USD 45 per seat", "EUR 860 per month"),
        ("36.50港元/次", "17.80美元/人"), ("19块05分", "52块37分")
    ] { try await expectOneValue(a, b) }
}

@Test func adjacentDimensionsWithAnExplicitUnitStayTogether() async throws {
    for (a, b) in [
        ("148 × 210 mm", "105 × 148 mm"), ("24.5×80cm", "79.5×30cm"),
        ("1920 x 1080 px", "1080 x 720 px"), ("25 × 75 × 19 英寸", "18 × 55 × 22 英寸"),
        ("42 × 20 × 30 mm", "21 × 20 × 35 mm")
    ] { try await expectOneValue(a, b) }
}

@Test func aChangeToTheScaleOrOrderLabelCanLeaveEveryDigitUntouched() async throws {
    for (a, b) in [
        ("5 %", "5 ‰"), ("5\u{a0}‰", "5\u{202f}％"), ("10 %", "10"),
        ("5 %", "5 "), ("10\u{a0}‰!", "10\u{a0}!"), ("10\u{202f}％后", "10\u{202f}后"),
        ("−0.45\u{202f}%", "−0.45"), ("١٢٫٣٤ %", "١٢٫٣٤ ‰"), ("２５ ％", "２５ ‰"),
        ("10%", "10 ‰"), ("−10%", "+10 %"), ("+12.50 %", "+12.5%"), ("15%", "150 %"),
        ("1.1e-3 %", "1.1e-3 ‰"), ("1e-2%", "1e+2 %"),
        ("PO-36", "SO-36"), ("PO-36", "PO-36-A"), ("SO-36-MK", "PO-36"),
        ("SKU-122-A", "SKU-122-D"), ("SKU-12345678-AB", "SO-12345678-XY")
    ] { try await expectOneValue(a, b) }
}

@Test func aScaleOrOrderCueRequiresTheWholeField() async throws {
    for (a, b) in [
        ("title %", "title ‰"), ("10\t%", "10\t‰"), ("10\n%", "10\n‰"), ("10  %", "10  ‰"),
        ("10 % 3", "10 / 3"), ("10 % 3", "10 & 3"), ("10 %s", "10 %d"),
        ("10 %\u{301}", "10 ‰\u{301}"), ("10 %", "10 ‰\u{301}"),
        ("10 %", "10 €"), ("10 %", "10 °C"), ("10 % off", "10 kg now"),
        ("x10 %", "x10 ‰"), ("v1.0 %", "v1.0 ‰"), ("01:30 %", "01:30 ‰"),
        ("Ａ10 %", "Ａ10 ‰"), ("10 %Ａ", "10 ‰Ａ"), ("$10 %", "$10 ‰"),
        ("NO-123-A", "NO-123-B"), ("PO-1-A", "PO-1-B"), ("PO-123456789-A", "PO-123456789-B"),
        ("SO-123-AM", "SO-123-PM"), ("extraPO-123-A", "extraPO-123-B"),
        ("SO-123-A.txt", "SO-123-B.txt"), ("dir/PO-12-A", "dir/PO-12-B"),
        ("PO-123-A@example.invalid", "PO-123-B@example.invalid"),
        ("PO-123-A-CD", "PO-123-B-CD"), ("SKU-123-ABX", "SKU-123-ABY"),
        ("PO-123-A\u{301}", "PO-123-B\u{301}")
    ] {
        let result = try await DraftReview.compare(a, b)
        let review = try #require(result)
        #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(a) → \(b)")
    }
}

@Test func denseScaleSpacingDoesNotUndoFormattingOrMissAChangedSign() async throws {
    for n in [25, DraftReview.groupLimit, DraftReview.groupLimit + 1, 500] {
        let before = String(repeating: "5% ", count: n), after = String(repeating: "5 % ", count: n)
        for (a, b) in [(before, after), (after, before)] {
            let result = try await DraftReview.compare(a, b)
            let review = try #require(result)
            #expect(review.grouped == (n > DraftReview.groupLimit))
            #expect(review.edits.count <= DraftReview.groupLimit)
            #expect(review.edits.allSatisfy { $0.details.isEmpty })
            if n <= DraftReview.groupLimit {
                #expect(review.edits.count == n)
                let ids = Set((0..<n).filter { $0.isMultiple(of: 2) })
                let mixed = (0..<n).map { ids.contains($0) == (a == before) ? "5% " : "5 % " }.joined()
                #expect(review.preview(rejecting: ids).text.utf8.elementsEqual(mixed.utf8))
            }
        }
        let changed = try await DraftReview.compare(before + "−5%", after + "+5 %")
        let mixed = try #require(changed)
        #expect(mixed.edits.contains { $0.details == .number })
    }
}

@Test func aDateOrLinkElsewhereOnTheLineDoesNotTurnSpacingIntoAValueChange() async throws {
    for label in ["10:30 kg/day ", "https://example.invalid/10%20 "] {
        let before = String(repeating: label + "5%\n", count: 500)
        let after = String(repeating: label + "5\u{202f}%\n", count: 500)
        for (a, b) in [(before, after), (after, before)] {
            let result = try await DraftReview.compare(a, b)
            let review = try #require(result)
            #expect(review.grouped)
            #expect(review.edits.count <= DraftReview.groupLimit)
            #expect(review.edits.allSatisfy { $0.details.isEmpty })
        }
    }
}

@Test func anUnbrokenUnicodePrefixCanSpanSeveralBlocksBeforePercentageSpacing() async throws {
    for offset in 0...3 {
        let prefix = String(repeating: "a", count: offset) + String(repeating: "🕊️", count: 300)
        let a = String(repeating: "5% ", count: 256), b = String(repeating: "5 % ", count: 256)
        let result = try await DraftReview.compare(prefix + a, prefix + b)
        let review = try #require(result)
        #expect(!review.grouped)
        #expect(review.edits.count == 256)
        #expect(review.edits.allSatisfy { $0.details.isEmpty })
        #expect(review.preview().text.utf8.elementsEqual((prefix + b).utf8))
    }
}
