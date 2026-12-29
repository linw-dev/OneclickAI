import Foundation
import OneclickReview
import Testing

// Exercise the same bulk choice as the offline reviewer, then every manual
// combination. Keeping a price must not change the adjoining sentence.
private func reviewParts(
    _ old: [String], _ new: [String], details: [ReviewDetails], separator: String = " "
) async throws {
    for (original, proposed) in [(old, new), (new, old)] {
        let a = original.joined(separator: separator), b = proposed.joined(separator: separator)
        let label = Comment(rawValue: "\(a.debugDescription) → \(b.debugDescription)")
        let result = try await DraftReview.compare(a, b)
        let review = try #require(result)
        try #require(review.edits.count == details.count, label)
        #expect(review.edits.map(\.details) == details, label)
        let marked = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
        let expected = details.indices.map { details[$0].isEmpty ? proposed[$0] : original[$0] }
        #expect(review.preview(rejecting: marked).text.utf8.elementsEqual(expected.joined(separator: separator).utf8), label)
        for mask in 0..<(1 << details.count) {
            let keep = Set(details.indices.filter { mask & (1 << $0) != 0 })
            let parts = details.indices.map { keep.contains($0) ? original[$0] : proposed[$0] }
            let preview = review.preview(rejecting: keep)
            #expect(preview.text.utf8.elementsEqual(parts.joined(separator: separator).utf8), label)
            for edit in review.edits {
                let slice = (preview.text as NSString).substring(with: preview.ranges[edit.id])
                let choice = keep.contains(edit.id) ? edit.original : edit.proposed
                #expect(slice.utf8.elementsEqual(choice.utf8), label)
            }
        }
    }
}

@Test func aDateOrLabeledClockCanBeKeptWithoutItsPreposition() async throws {
    for (old, new) in [
        ("2027/08/13", "2027/09/17"), ("2027-08-13", "2027-09-17"),
        ("May 14, 2027", "June 19, 2028"), ("2nd May 2027", "3rd June 2028"),
        ("6:15 AM", "8:40 PM"), ("9:15 AM UTC", "11:00 PM PST"),
        ("9:30 AM [UTC]", "4:30 PM [CET]")
    ] {
        try await reviewParts(["Redeem by", old], ["Valid until", new], details: [[], .number])
        try await reviewParts([old, "on Sunday."], [new, "this Sunday."], details: [.number, []])
        try await reviewParts(["Available from", old, "at home."], ["Ends on", new, "in class."],
                              details: [[], .number, []])
    }
}

@Test func billingAndEventUnitsStayWithTheValueButNotTheNextWord() async throws {
    for (old, new) in [
        ("￥16/人", "￥48/桌"), ("11 元／账户", "27 元／账号"), ("¥89/人", "¥720/组"),
        ("USD 0.08 per GB", "USD 7.90 per account"), ("US$0.15/word", "US$18/page"),
        ("€13.50/user", "€13.50/license"), ("300 件/小时", "6 件/分钟"),
        ("42 requests/min", "2 requests/s"), ("8 scans/s", "440 scans/min"),
        ("12°/s", "680°/min"), ("20°C/h", "68°F/min"), ("5°C/h", "5°F/min"),
        ("16 transactions per second", "16 transactions per minute"), ("12 pt", "12 px")
    ] {
        try await reviewParts(["Old:", old, "today."], ["New:", new, "later."], details: [[], .number, []])
    }
}

@Test func shippingAndWeightPricesKeepTheWholeDenominator() async throws {
    for (old, new) in [
        ("$6 per parcel", "$15 per order"), ("$6 per package", "$6 per shipment"),
        ("€15/kg", "€7/lb"), ("$2/oz", "$2/g"), ("USD 40/ton", "USD 41/tonne")
    ] {
        try await reviewParts(["Delivery is " + old, "this week."], ["Delivery is " + new, "through Friday."],
                              details: [.number, []])
    }
    for (old, new) in [
        ("9.80 元/公斤", "6.50 元/斤"), ("9.80 元/公斤", "9.80 元/斤"),
        ("3元／斤", "7元／磅"), ("2元/克", "7元/千克"), ("￥14/吨", "￥18/噸")
    ] {
        try await reviewParts(["小米 " + old + "，", "自提。"], ["小米 " + new + "，", "送货。"],
                              details: [.number, []], separator: "")
    }
}

@Test func anAddressOrPathAfterASlashIsNotABillingUnit() async throws {
    for (a, b) in [
        ("parcel/fee", "package/cost"), ("shipment.csv", "order.txt"), ("lb@a.invalid", "kg@b.invalid"),
        ("token.json", "message.txt"), ("account/user", "license/team"),
        ("token@a.invalid", "message@b.invalid"), ("account+qa@a.invalid", "license+ops@b.invalid"),
        ("account_qa", "license_rare"), ("word#preview", "page#release"),
        ("account?from=home", "license?from=work"), ("token-log", "message-list")
    ] {
        for (x, y) in [(a, b), (b, a)] {
            for cost in ["120", "150"] {
                let result = try await DraftReview.compare("Budget $120 / " + x, "Budget $" + cost + " / " + y)
                let review = try #require(result)
                let held = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
                #expect(review.preview(rejecting: held).text == "Budget $120 / " + y)
                #expect(held.count == (cost == "120" ? 0 : 1))
            }
        }
    }
    for (old, new) in [("min.csv", "hour.tsv"), ("min/log", "hour/audit"), ("min+old", "hour+new")] {
        let result = try await DraftReview.compare("12 requests/" + old, "24 requests/" + new)
        let review = try #require(result)
        let held = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
        #expect(review.preview(rejecting: held).text == "12 requests/" + new)
    }
}

@Test func switchColumnsDoNotMoveBetweenRepeatedAmounts() async throws {
    for (on, off) in [("ON", "OFF"), ("true", "false"), ("yes", "no"), ("enabled", "disabled"), ("开", "关")] {
        for padding in ["", " ", "\u{a0}"] {
            let a = padding + on + padding, b = padding + off + padding
            try await reviewParts(["12", a, "12", b], ["24", b, "24", a],
                                  details: [.number, [], .number, []], separator: "\t")
            try await reviewParts([a, "12", b, "12"], [b, "24", a, "24"],
                                  details: [[], .number, [], .number], separator: "\t")
        }
    }
    try await reviewParts(["12", "true", "12 kg"], ["24", "false", "24 lb"],
                          details: [.number, [], .number], separator: "\t")
}

@Test func tableHeadersDoNotSplitQuantitiesFromTheirUnits() async throws {
    for (prefix, old, new) in [
        ("Item\tWeight\tUnit\nBox\t", "12\tkg", "28\tlb"),
        ("商品\t数量\t单位\r\n面粉\t", "7\t公斤", "16\t千克"),
        ("Item\tCost\tCurrency\nPen\t", "14\tUSD", "70\tCAD"),
        ("Plan\tCurrency\tPrice\nBasic\t", "USD\t12", "EUR\t30"),
        ("Shift\tPeriod\tTime\nDesk\t", "AM\t09:00", "PM\t01:00"),
        ("Route\tLength\tNotes\nRamp\t35 m\tchecked\nTrail\t", "12\tmiles", "28\tyards")
    ] {
        try await reviewParts([prefix + old], [prefix + new], details: [.number])
    }
}

@Test func sizesRemainWholeWhenAComponentOrAUnitMoves() async throws {
    for (a, b) in [
        ("800 X 600 pixels", "1280 X 720 pixels"), ("24 by 36 inches", "18 by 24 inches"),
        ("90 cm × 180 cm", "95 cm × 210 cm"), ("640 × 480 px", "480 × 720 px"),
        ("4 in by 4 in", "6 ft by 4 ft"), ("4 cm by 6 cm", "6 mm by 8 mm by 10 mm"),
        ("4 cm x 6 cm", "4 mm x 6 mm"), ("４×６厘米", "６×８厘米"),
        ("4\u{a0}inches\u{a0}by\u{a0}6\u{a0}inches", "6\u{a0}inches\u{a0}by\u{a0}8\u{a0}inches")
    ] {
        try await reviewParts([a], [b], details: [.number])
        try await reviewParts(["Qty 4", a, "6 kg"], ["Pack 6", b, "8 lb"],
                              details: [.number, .number, .number], separator: "\t")
        try await reviewParts(["Size", a, "today."], ["Print", b, "later."], details: [[], .number, []])
    }
}

@Test func sizeBoundariesLeaveOtherChoicesAvailable() async throws {
    try await reviewParts(["4×6mm", "and", "2×3mm"], ["6×8mm", "or", "3×4mm"], details: [.number, [], .number])
    try await reviewParts(["12", "on", "4×6 cm", "3", "no"], ["14", "off", "6×8 cm", "7", "yes"],
                          details: [.number, [], .number, .number, []], separator: "\t")
    try await reviewParts(["1", "ON", "4 × 6 cm", "ON", "1", "ON"],
                          ["2", "OFF", "6 × 8 cm", "OFF", "3", "OFF"],
                          details: [.number, [], .number, [], .number, []], separator: "\t")
    for suffix in [" USD", " items"] {
        let rows = (["5", "4" + suffix], ["6", "8" + suffix])
        try await reviewParts(rows.0, rows.1, details: [.number, .number], separator: " by ")
    }
}

@Test func aSingleWidthChangeHasTheSameRangeAcrossSparseDrafts() async throws {
    let a = "42 cm × 35 cm × 19 cm", b = "42 cm × 31 cm × 19 cm"
    for length in [2, 60, 500] {
        let pad = String(repeating: "Spacious " + String(repeating: "l", count: 63) + " \n", count: length)
        let prefix = "📄 Cafe\u{301}\r\n"
        let before = prefix + "From 46 " + pad + a, after = prefix + "From 18 " + pad + b
        let result = try await DraftReview.compare(before, after)
        let review = try #require(result)
        #expect(review.edits.map(\.original) == ["46", a[...]])
        #expect(review.edits.map(\.proposed) == ["18", b[...]])
        let preview = review.preview(rejecting: [1])
        #expect(preview.text.utf8.elementsEqual((prefix + "From 18 " + pad + a).utf8))
        #expect(preview.ranges.last == NSRange(location: (prefix + "From 18 " + pad).utf16.count, length: a.utf16.count))
    }
}

@Test func aClockOrPriceCannotBecomeTheFirstNumberOfASize() async throws {
    let gap = " " + String(repeating: "paper quality 📦\r\n", count: 300)
    for (a, b, separator) in [
        ("08:30", "14:15", " × "), ("08：30", "14：15", " × "), ("USD 6", "EUR 7", "\t")
    ] {
        let left = "Ship" + gap + a + separator + "4 x 6 cm"
        let right = "Send" + gap + b + separator + "4 x 6mm"
        let result = try await DraftReview.compare(left, right)
        let review = try #require(result)
        #expect(review.edits.map(\.original) == ["Ship", a[...], "4 x 6 cm"])
        #expect(review.edits.map(\.proposed) == ["Send", b[...], "4 x 6mm"])
        #expect(review.edits.map(\.details) == [[], .number, .number])
        #expect(review.preview(rejecting: [1]).text == "Send" + gap + a + separator + "4 x 6mm")
        #expect(review.preview(rejecting: [2]).text == "Send" + gap + b + separator + "4 x 6 cm")
    }
}

@Test func aDateCannotHideAUnitChangeInTheNextColumn() async throws {
    let gap = " " + String(repeating: "tolerance ", count: 600)
    let left = "2026-12-07\u{202f}4 x 6 cm", right = "2026-11-08\u{202f}4 x 6mm"
    for (a, b) in [(left, right), (right, left)] {
        let result = try await DraftReview.compare("Ship" + gap + a, "Send" + gap + b)
        let review = try #require(result)
        #expect(review.edits.map(\.details) == [[], .number, .number])
        let expected = String(b.prefix(10)) + a.dropFirst(10)
        #expect(review.preview(rejecting: [2]).text.utf8.elementsEqual(("Send" + gap + expected).utf8))
    }
}

@Test func keepAllSizeComponentsWithoutRestoringTheAdjacentPhrase() async throws {
    let gap = " " + String(repeating: "tolerance ", count: 600)
    let feet = "2\u{a0}×\u{a0}3 ft", inches = "2×3in"
    let left = "Ship" + gap + feet + " red tag", right = "Send" + gap + inches + " blue bag"
    let result = try await DraftReview.compare(left, right)
    let review = try #require(result)
    #expect(review.edits.map(\.original) == ["Ship", feet[...], "red tag"])
    #expect(review.edits.map(\.proposed) == ["Send", inches[...], "blue bag"])
    #expect(review.edits.map(\.details) == [[], .number, []])
    #expect(review.preview(rejecting: [1]).text.utf8.elementsEqual(("Send" + gap + feet + " blue bag").utf8))
}

@Test func aSizeAfterAClockKeepsBothChoices() async throws {
    for (a, b) in [("9:30 AM", "9:30 PM"), ("9 AM", "9 PM"), ("9:30 AM UTC", "9:30 PM EST")] {
        try await reviewParts([a, "4 × 6 cm"], [b, "6 × 8 cm"], details: [.number, .number])
    }
    for (a, b) in [("$4", "€6"), ("USD 4", "EUR 6"), ("£ 4", "€ 6")] {
        try await reviewParts([a, "6 cm"], [b, "8 cm"], details: [.number, .number], separator: " × ")
    }
}

@Test func movingAMeasurementCannotDuplicateOrDeleteTheOtherValue() async throws {
    for field in ["9:30 AM UTC", "2026-12-25", "Price $12.99", "2 × 3 cm", "https://a.invalid/x/4x6px.png"] {
        for gap in [" ", ", ", " | ", "\t", "\r\n"] {
            let a = field + gap + "4 × 6 cm", b = "6 × 8 cm" + gap + field
            for (before, after) in [(a, b), (b, a)] {
                let result = try await DraftReview.compare(before, after)
                let review = try #require(result)
                try #require(review.edits.count <= 6)
                for mask in 0..<(1 << review.edits.count) {
                    let keep = Set(review.edits.indices.filter { mask & (1 << $0) != 0 })
                    let preview = review.preview(rejecting: keep)
                    #expect(preview.text.components(separatedBy: field).count == 2, "\(before) → \(after)")
                    #expect(preview.text.utf8.elementsEqual(before.utf8) || preview.text.utf8.elementsEqual(after.utf8))
                }
            }
        }
    }
}

@Test func widthAndHeightStayTogetherEvenAfterManyUnrelatedNumbers() async throws {
    for n in [495, 496, 513, 1200] {
        let lead = " " + String(repeating: "a ", count: n) + "1 2 3 4 5 6 7 8 9 |"
        let a = "Head" + lead + "4 × 6 cm| End", b = "Tail" + lead + "6 × 8 cm| Done"
        for (x, y) in [(a, b), (b, a)] {
            let result = try await DraftReview.compare(x, y)
            let review = try #require(result)
            try #require(review.edits.count == 3, "padding \(n)")
            #expect(review.edits.map(\.details) == [[], .number, []])
            let expected = x == a ? "Tail" + lead + "4 × 6 cm| Done" : "Head" + lead + "6 × 8 cm| End"
            #expect(review.preview(rejecting: [1]).text == expected)
        }
    }
}

@Test func ordinaryWordsOnBothSidesOfARateRemainIndependent() async throws {
    try await reviewParts(["Old", "12 requests/min", "done"], ["New", "21 requests/hour", "started"],
                          details: [[], .number, []])
    try await reviewParts(["Suggested pace", "36 km/h"], ["Safe speed", "10 m/s"], details: [[], .number])
}

@Test func adjacentReadingsKeepEachUnitOnItsOwnSideOfTheGap() async throws {
    for gap in [" ", "\t", "  ", " \t ", "\u{a0}", "\u{202f}"] {
        for (a, b) in [
            ("25 kg", "25lb"), ("25°C", "25 °F"), ("18°C", "68°F"),
            ("4 km", "5 mi"), ("15:00", "16:00"), ("8 AM", "10 PM"),
            ("25", "68"), ("2026-12-25", "2027-01-15")
        ] {
            try await reviewParts([a, "25.5元/公斤", "自提"], [b, "40.7元/斤", "送货"],
                                  details: [.number, .number, []], separator: gap)
        }
        try await reviewParts(["25 kg", "18°C"], ["25lb", "68°F"],
                              details: [.number, .number], separator: gap)
        try await reviewParts(["18°C", "4 km"], ["68°F", "5 mi"],
                              details: [.number, .number], separator: gap)
    }
    try await reviewParts(["Send", "25 kg", "18°C", "now."], ["Pack", "25lb", "68°F", "later."],
                          details: [[], .number, .number, []])
    try await reviewParts(["装运", "25°C", "２５．５元/公斤", "自提"], ["发货", "25 °F", "４０．７元/斤", "送货"],
                          details: [[], .number, .number, []], separator: "\t")
}

@Test func ambiguousPeriodsAndSpacedAmountsAreNotIndependentMeasurements() async throws {
    try await reviewParts(["USD 1 250.00"], ["EUR 2 380.00"], details: [.number])
    try await reviewParts(["9 AM 25"], ["9PM 68"], details: [.number])
}

@Test func aRepeatedNumberCannotPullAUnitAcrossTheNextReading() async throws {
    for gap in [" ", "\t", "\u{202f}"] {
        try await reviewParts(["25 m", "25 km/h"], ["25km", "25m/s"],
                              details: [.number, .number], separator: gap)
    }
    try await reviewParts(["Send", "25 kg", "25°C", "now."], ["Pack", "25lb", "68°F", "later."],
                          details: [[], .number, .number, []])
    try await reviewParts(["Ship now", "25 公斤", "25 °F", "for handover."], ["Pack", "25磅", "68°C", "later."],
                          details: [[], .number, .number, []])
}

@Test func aUnitPrefixInAnOrdinaryWordStaysAttached() async throws {
    let a = "Send 25 kg 25 克服 today.", b = "Pack 25lb 68 磅礴 later."
    for (before, after) in [(a, b), (b, a)] {
        let result = try await DraftReview.compare(before, after)
        let review = try #require(result)
        try #require(review.edits.count <= 6)
        for mask in 0..<(1 << review.edits.count) {
            let keep = Set(review.edits.indices.filter { mask & (1 << $0) != 0 })
            let text = review.preview(rejecting: keep).text
            #expect(text.contains("克服") != text.contains("磅礴"))
        }
    }
}

@Test func repeatedReadingsRespectMatchingRowAndColumnBoundaries() async throws {
    for newline in ["\n", "\r\n", "\u{2028}"] {
        try await reviewParts(["A: 12lb ", "20°F" + newline], ["A: 20 kg ", "20°C" + newline],
                              details: [.number, .number], separator: "")
        try await reviewParts(["标题" + newline, "25 kg ", "25°C", newline + "自提"],
                              ["变更" + newline, "25lb ", "68°F", newline + "送货"],
                              details: [[], .number, .number, []], separator: "")
    }
    for gap in [" ", "\t", "\u{a0}", "\u{202f}"] {
        try await reviewParts(["label\t", "25 kg" + gap, "25°C\t", "check"],
                              ["note\t", "25lb" + gap, "68°F\t", "accepted"],
                              details: [[], .number, .number, []], separator: "")
    }
}

@Test func aTitleMatchingTheFinalNoteCannotDeleteOrDuplicateBothReadings() async throws {
    for gap in [" ", "\t", "\u{a0}", "\u{202f}"] {
        try await reviewParts(["寄出 ", "25lb" + gap, "25°F ", "送货。"], ["收货 ", "5 kg" + gap, "12°C ", "自提。"],
                              details: [[], .number, .number, []], separator: "")
        try await reviewParts(["装车 ", "42 kg" + gap, "17°C ", "到货。"], ["卸货 ", "36lb" + gap, "83°F ", "出库。"],
                              details: [[], .number, .number, []], separator: "")
    }
    try await reviewParts(["Send now", "42 kg", "17°C", "Pickup note."], ["Pickup", "36lb", "83°F", "Hold."],
                          details: [[], .number, .number, []])
}

@Test func aLetterInTheCaptionCannotTakeThePlaceOfAUnit() async throws {
    try await reviewParts(["Code A", "42 kg", "17°C", "Label A."], ["Label B", "36lb", "83°F", "Code C."],
                          details: [[], .number, .number, []])
    try await reviewParts(["Grade F", "42 kg", "17°C", "Ready."], ["Class C", "36lb", "83°F", "Released."],
                          details: [[], .number, .number, []])
}

@Test func theSameTokenPositionMayBeAUnitOrATitle() async throws {
    try await reviewParts(["Box", "5°C", "7kg", "send items today"],
                          ["Fine grade lot C", "12lb", "17m", "Calibrated"],
                          details: [[], .number, .number, []])
}

@Test func aShiftedReadingCannotReuseTheNextNumberOrUnit() async throws {
    try await reviewParts(["68°F", "18 mins"], ["18°C", "15 mins"], details: [.number, .number])
    try await reviewParts(["3.6 m", "8.1 km/h"], ["7.2km", "9.4m/s"], details: [.number, .number])
    try await reviewParts(["Store", "5 kg 5kg", "old"], ["Use", "5 kg 7 lb", "new"],
                          details: [[], .number, []])
}

@Test func shortRatesAndClocksKeepTheirLabelsApartFromTheNextNote() async throws {
    for gap in [" ", "\t", "\u{202f}"] {
        try await reviewParts(["€12/kg", "8 AM", "自提"], ["€24/lb", "10 PM", "送货"],
                              details: [.number, .number, []], separator: gap)
        try await reviewParts(["标签\t", "19.5元/公斤" + gap, "13°C\t", "交货"],
                              ["出货\t", "32元/斤" + gap, "68°F\t", "暂存"],
                              details: [[], .number, .number, []], separator: "")
    }
    try await reviewParts(["Send", "6 kg", "7 AM UTC", "now."], ["Pack", "32lb", "11 PM CET", "later."],
                          details: [[], .number, .number, []])
}

@Test func aMovedReadingStaysWithItsNeighborUnlessColumnsSeparateThem() async throws {
    try await reviewParts(["装车", "5 kg 12°C", "到货"], ["卸货", "12°C 5 kg", "入库"],
                          details: [[], .number, []])
    for gap in ["\t", "\n", "\r\n"] {
        try await reviewParts(["5 kg", "12°C"], ["12°C", "5 kg"], details: [.number, .number], separator: gap)
    }
}
