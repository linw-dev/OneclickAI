import Foundation
import OneclickReview
import Testing

private func checkLabel(_ old: String, _ new: String, lead: String = "", tail: String = "") async throws {
    for (a, b) in [(old, new), (new, old)] {
        let before = lead + a + tail, after = lead + b + tail
        let result = try await DraftReview.compare(before, after)
        let review = try #require(result)
        let label = Comment(rawValue: "\(a) → \(b)")
        #expect(review.edits.map(\.details) == [.number], label)
        #expect(review.edits.map(\.original) == [a[...]], label)
        #expect(review.edits.map(\.proposed) == [b[...]], label)
        for reject in [true, false] {
            let chosen = reject ? a : b
            let preview = review.preview(rejecting: reject ? [0] : [])
            #expect(preview.text.utf8.elementsEqual((reject ? before : after).utf8), label)
            #expect(preview.ranges == [NSRange(location: lead.utf16.count, length: chosen.utf16.count)], label)
        }
    }
}

@Test func dayPeriodsAndZonesStayTogetherWhenDigitsDoNotChange() async throws {
    for (old, new) in [
        ("9 AM", "9 PM"), ("9:30 AM UTC", "9:30 PM PST"),
        ("9:30 AM CST", "9:30 PM HKT"), ("9:30 AM JST", "9:30 PM UTC"),
        ("9:30 AM [UTC]", "9:30 PM [PST]"), ("9:30 AM  GMT", "9:30 PM  CEST"),
        ("9:30 AM (PST)", "9:30 PM (EST)"), ("9:30 am PT", "9:30 pm ET"),
        ("9:30 AM, UTC", "9:30 PM, PST"), ("9:30 AM UTC+02:00", "9:30 PM UTC-05:00"),
        ("9:30 AM UTC+02:00", "9:30 PM UTC"), ("9:30 AM [UTC+02:00]", "9:30 PM [BRT-03:00]"),
        ("a.m. 9:30", "p.m. 9:30"), ("9:30\u{202f}AM", "9:30\u{202f}PM"),
        ("上午９：３０", "下午９：３０"), ("上午9点半", "下午9点整"), ("上午9时30分", "下午9时30分")
    ] {
        try await checkLabel(old, new, lead: "✉️ Cafe\u{301}\r\n", tail: "。")
    }
    try await checkLabel("上午9点半", "下午9点整", lead: "星期四", tail: "开会。")
    try await checkLabel("9:30 AM", "9:30 PM", tail: " 12 July 2026")
}

@Test func weightChangesBeforeChineseProductNamesKeepTheNumber() async throws {
    for (a, b) in [
        ("2.5 公斤", "2.5 磅"), ("１.２公斤", "１.２斤"), ("3千克", "3克"),
        ("4\u{a0}吨", "4\u{a0}磅"), ("3\u{202f}噸", "3\u{202f}斤")
    ] {
        try await checkLabel(a, b, lead: "📦\r\n需要 ", tail: "荔枝。")
    }
    let result = try await DraftReview.compare("这次要 2.5 公斤荔枝。", "麻烦装 2.5 磅荔枝。")
    let review = try #require(result)
    #expect(review.edits.map(\.details) == [[], .number])
    #expect(review.preview(rejecting: [1]).text == "麻烦装 2.5 公斤荔枝。")
}

@Test func ordinaryWordsAndFileNamesAreNotWeights() async throws {
    for (a, b) in [
        ("克服", "磅礴"), ("斤斤计较", "克制"), ("公斤数", "磅秤"),
        ("磅.txt", "公斤.txt"), ("斤/草稿", "克/草稿"), ("磅@a.invalid", "斤@b.invalid"),
        ("\t斤", "\t吨"), ("\n公斤", "\n磅")
    ] {
        let result = try await DraftReview.compare("2.5 " + a, "2.5 " + b)
        let review = try #require(result)
        #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(a) → \(b)")
    }
}

@Test func writtenClocksRequireAPeriodAndACompleteHour() async throws {
    for (old, new) in [
        ("上午八点半", "下午三点整"), ("中午十二点", "晚上十一点半"),
        ("上午八点", "早上七点半"), ("上午十点", "上午十二点"),
        ("下午两点", "下午两点半"), ("清晨五点", "凌晨兩點半")
    ] {
        try await checkLabel(old, new, lead: "📓\r\n补课时间为", tail: "。")
        try await checkLabel(old, new, lead: "老地点，", tail: "开会。")
    }
    let result = try await DraftReview.compare("上午八点半，请带书。", "下午三点整，请带伞。")
    let review = try #require(result)
    #expect(review.edits.map(\.details) == [.number, []])
    #expect(review.preview(rejecting: [0]).text == "上午八点半，请带伞。")
}

@Test func writtenClocksKeepMinutesAndQuartersWithTheHour() async throws {
    for (old, new, tail) in [
        ("上午八点二十分", "下午两点五十分", "开门。"),
        ("上午九点零五分", "下午三点十分", "发车。"),
        ("上午十点一刻", "下午三点三刻", "入场。"),
        ("清晨五點鐘", "晚上九點鐘", "在门厅。"),
        ("上午十一点五十九分", "中午十二点", "。"),
        ("上午十点五分", "上午十点二十分", "上课。"),
        ("下午三点半", "下午三点三十分", "（15:30）"),
        ("上午八点", "下午两点", "（周六）")
    ] {
        try await checkLabel(old, new, lead: "👩🏽‍💻 Cafe\u{301}\r\n12/25 ", tail: tail)
    }
}

@Test func writtenAndNumericVersionsOfOneTimeStayTogether() async throws {
    for (old, new) in [
        ("上午八点一刻（08:15）", "下午三点三刻（15:45）"),
        ("上午八点二十分（08:20）", "下午三点三十分（15:30）"),
        ("上午八点钟 (08:00)", "下午两点钟 (14:00)")
    ] {
        let value = try await DraftReview.compare(old + "，带书。", new + "，带伞。")
        let review = try #require(value)
        try #require(review.edits.map(\.details) == [.number, []], "\(old) → \(new)")
        #expect(review.preview(rejecting: [0]).text == old + "，带伞。")
        #expect(review.preview(rejecting: [1]).text == new + "，带书。")
    }
}

@Test func writtenClocksAvoidIncompleteMinutesAndCompoundWords() async throws {
    for suffix in [
        "八点六十分。", "八点二十零分。", "八点十十分。", "八点五十", "十三点五分。",
        "十点一刻钟", "三点一刻度", "三点钟表", "八点五分钟", "九点十分数",
        "五点二十分之一", "九点三十分.csv", "六点入场券", "八点开门红", "十一点二十\n分。"
    ] {
        let value = try await DraftReview.compare("上午" + suffix, "下午" + suffix)
        let review = try #require(value)
        #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(suffix)")
    }
}

@Test func nearbyHanWordsAndPathsAreNotWrittenClocks() async throws {
    for suffix in ["八点心", "两点击", "一点点", "十点半径", "三点整理", "十二点菜",
                   "一二点", "十三点", "三点.txt", "三点/笔记", "九点@name.test", "三\n点整"] {
        let result = try await DraftReview.compare("上午" + suffix, "下午" + suffix)
        let review = try #require(result)
        #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(suffix)")
    }
}

@Test func aBuildingLetterAndRoomNumberAreOneChoice() async throws {
    for (old, new) in [
        ("B座305室", "C座218室"), ("A栋702室", "D栋702室"), ("B棟６０２室", "C棟２２０１室"),
        ("A幢 101室", "D幢 203室"), ("A号楼701室", "F号楼404室"), ("H號樓904室", "B號樓904室")
    ] {
        try await checkLabel(old, new, lead: "📍\r\n地点为", tail: "。")
    }
    for (old, new) in [("B座305室", "C座218室"), ("C座218室", "B座305室")] {
        let before = "排练是09:15。前往" + old + "，签到。"
        let after = "排练是17:40。改至" + new + "，登记。"
        let result = try await DraftReview.compare(before, after)
        let review = try #require(result)
        #expect(review.edits.map(\.details) == [.number, [], .number, []])
        #expect(review.preview(rejecting: [0, 2]).text == "排练是09:15。改至" + old + "，登记。")
        #expect(review.preview(rejecting: [2]).text == "排练是17:40。改至" + old + "，登记。")
    }
}

@Test func roomLikeFileNamesAndIncompleteLabelsStayUnmarked() async throws {
    for (lead, rest) in [
        ("AB", "座305室"), ("dir/", "栋305室"), ("", "座305室.txt"), ("", "座305室/page"),
        ("", "座305室@desk.invalid"), ("", "座\t305室"), ("", "座305份"), ("", "座3\n05室")
    ] {
        let result = try await DraftReview.compare(lead + "B" + rest, lead + "C" + rest)
        let review = try #require(result)
        #expect(review.edits.allSatisfy { $0.details.isEmpty })
    }
}

@Test func movingWordsAcrossAStableDateDoesNotCreateAnIdenticalNumberChoice() async throws {
    for field in ["2027-05-15", "PM9:12"] {
        for (a, b) in [("5 x 6 cm", "4 x 8 cm"), ("7x6m", "2x3in")] {
            let old = a + "\n" + field + " call"
            let new = b + " call me\n" + field
            for (x, y, expected) in [(old, new, a + " call me\n" + field), (new, old, b + "\n" + field + " call")] {
                let value = try await DraftReview.compare(x, y)
                let review = try #require(value)
                #expect(review.edits.allSatisfy { !$0.original.utf8.elementsEqual($0.proposed.utf8) })
                let marked = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
                #expect(marked.count == 1)
                #expect(review.preview(rejecting: marked).text.utf8.elementsEqual(expected.utf8))
                #expect(review.preview().text.utf8.elementsEqual(y.utf8))
                #expect(review.preview(rejecting: Set(review.edits.indices)).text.utf8.elementsEqual(x.utf8))
            }
        }
    }
}

@Test func aWordEndingBesideAValueDoesNotMoveWithTheNumber() async throws {
    for (old, new, x, y) in [
        ("目标均速", "建议速度", "16 km/h", "5 m/s"),
        ("押金一共", "押金共计", "1,860 元", "2,040 元")
    ] {
        for gap in [" ", "\u{a0}", "\u{202f}"] {
            let a = old + gap + x, b = new + gap + y
            for (first, second, keep) in [(a, b, new + gap + x), (b, a, old + gap + y)] {
                let value = try await DraftReview.compare(first, second)
                let review = try #require(value)
                let ids = Set(review.edits.filter { $0.details.contains(.number) }.map(\.id))
                #expect(ids.count == 1)
                #expect(review.preview(rejecting: ids).text.utf8.elementsEqual(keep.utf8))
            }
        }
    }
}

@Test func volumeChangesKeepTheQuantityWhenTheDigitsStayPut() async throws {
    for (a, b) in [
        ("12 升", "12 加仑"), ("12公升", "12加侖"), ("12 毫升", "12 加仑"),
        ("12 ml", "12 l"), ("12 L", "12 gal"), ("12 mL", "12 gallons"),
        ("1 l", "1 gallon"), ("１.５\u{202f}公升", "１.５\u{202f}gal")
    ] {
        try await checkLabel(a, b, lead: "🫙\r\n容量 ", tail: "。")
    }
    try await checkLabel("12 升", "12 加仑")
    try await checkLabel("4 gal", "4 L", lead: "Use ", tail: " of water.")
}

@Test func addingOrRemovingAUnitOnAnIntegerRowKeepsTheQuantityInView() async throws {
    for label in ["公升", " 毫克", " kg", "°C", "\u{a0}mL", "\u{202f}millilitres", " gallons"] {
        try await checkLabel("12" + label, "12", lead: "🫙\r\n", tail: "\u{2028}End")
    }
    try await checkLabel("12 ", "12kg")
    try await checkLabel("12\u{a0}", "12 kg")
    for gap in ["\n", "\r\n", "\u{85}", "\u{2028}", "\u{2029}"] {
        let result = try await DraftReview.compare("12 kg" + gap + "12", "12" + gap + "12 kg")
        let review = try #require(result)
        #expect(review.edits.map(\.line) == [1, 2])
        #expect(review.edits.map(\.details) == [.number, .number])
        #expect(review.edits.map(\.original) == ["12 kg", "12"])
        #expect(review.edits.map(\.proposed) == ["12", "12 kg"])
        #expect(review.preview(rejecting: [0]).text == "12 kg" + gap + "12 kg")
        #expect(review.preview(rejecting: [1]).text == "12" + gap + "12")
    }
}

@Test func repeatedAmountsOnDifferentRowsDoNotBorrowEachOthersUnits() async throws {
    for gap in ["\n", "\r\n", "\u{85}", "\u{2028}", "\u{2029}"] {
        // Moving the line "x" can align "1m" on line four with "1"
        // on line three. Both middle lines are actually unchanged.
        let old = ["1g", "x", "1", "1m", "1m"].joined(separator: gap)
        let new = ["1m", "1g", "1", "1m", "x"].joined(separator: gap)
        let result = try await DraftReview.compare(old, new)
        let review = try #require(result)
        #expect(review.edits.filter { $0.details.contains(.number) }.map(\.line) == [1])
        #expect(review.preview().text == new)
        #expect(review.preview(rejecting: Set(review.edits.indices)).text == old)
    }
}

@Test func aLabeledReadingCanLoseOnlyItsUnitInASentence() async throws {
    for (full, number, lead, tail) in [
        ("3米", "3", "长", "。"),
        ("4℃", "4", "", "。"),
        ("−18\u{202f}°C", "−18", "The temperature is ", "."),
        ("１．２米", "１．２", "净宽", "，可通行。"),
        ("450 g", "450", "This parcel weighs ", " including packaging."),
        ("12 kg", "12", "包装总重为", "，请核对。"),
        ("١٢٫٥\u{a0}cm", "١٢٫٥", "📐\r\nWidth: ", ".")
    ] {
        try await checkLabel(full, number, lead: lead, tail: tail)
    }
    for line in ["\r\n", "\r", "\n", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}"] {
        try await checkLabel("9 mm", "9", lead: "Guide" + line + "Length: ", tail: "." + line + "Done.")
    }
}

@Test func aShortReadingAndGroupedOrMixedDigitsRetainTheSameBoundaries() async throws {
    for value in ["12", "1\u{202f}250", "1\u{a0}250", "١٢3", "3\u{301}", "0.25",
                  String(repeating: "1", count: 16), String(repeating: "1", count: 17)] {
        try await checkLabel(value + " kg", value, lead: "Note\u{85}Weight is ", tail: ".")
    }
    for gap in ["\r\n", "\u{85}", "\u{2028}"] {
        let prefix = "Weight" + gap + "is "
        let result = try await DraftReview.compare(prefix + "28 kg.", prefix + "28.")
        let review = try #require(result)
        #expect(review.edits.allSatisfy { $0.details.isEmpty })
    }
    let result = try await DraftReview.compare("Weight \u{600}5 kg.", "Weight \u{600}5.")
    let review = try #require(result)
    #expect(review.edits.allSatisfy { $0.details.isEmpty })
}

@Test func retainingTheReadingDoesNotUndoTheOtherWording() async throws {
    let a = "Original weight is 12 kg.", b = "Listed weight is 12."
    let result = try await DraftReview.compare(a, b)
    let review = try #require(result)
    #expect(review.edits.map(\.details) == [[], .number])
    #expect(review.preview(rejecting: [1]).text == "Listed weight is 12 kg.")
    #expect(review.preview(rejecting: [0]).text == "Original weight is 12.")
}

@Test func inlineUnitsStayOutOfCodesAndUnrelatedReadings() async throws {
    for (left, right) in [
        ("Keep at 20°C.", "Version 20."), ("Tag 145ft.", "Tag 145."),
        ("Print “24°C” here.", "Print “24” here."), ("零件批号为530mm。", "零件批号为530。"),
        ("Ticket 204 kg.", "Ticket 204."), ("Width: 3 kg.", "Width: 3."),
        ("Mass: 12 kg/day.", "Mass: 12/day."), ("Width: 12cm.txt", "Width: 12.txt"),
        ("长3米饭。", "长3饭。"), ("Weight: 12 kg per pack.", "Weight: 12 per pack."),
        ("Summary\nMass: 5 kg.", "Summary\nExtra\nMass: 5.")
    ] {
        for (a, b) in [(left, right), (right, left)] {
            let result = try await DraftReview.compare(a, b)
            let review = try #require(result)
            #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(a) → \(b)")
        }
    }
}

@Test func groupedReadingsLeaveTheIntroductoryChoiceAlone() async throws {
    let a = "Old.\n" + String(repeating: "Mass: 12 kg.\n", count: 253) + "Send 3 kg now."
    let b = "New.\n" + String(repeating: "Mass: 12.\n", count: 253) + "Store 4 lb later."
    let result = try await DraftReview.compare(a, b)
    let review = try #require(result)
    #expect(review.grouped)
    let flagged = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
    #expect(review.preview(rejecting: flagged).text.hasPrefix("New.\n"))
}

@Test func ambiguousUnitsDoNotBorrowDigitsFromOtherFields() async throws {
    for (left, right) in [
        ("12  kg", "12 "), ("12\u{a0} kg", "12\u{a0}"), ("12\tkg", "12"),
        ("12 gal", "12"), ("12 l", "12"), ("12 升职", "12"), ("SKU-12 kg", "SKU-12"),
        ("12kg.txt", "12.txt"), ("12 kg/day", "12/day")
    ] {
        for (a, b) in [(left, right), (right, left)] {
            let result = try await DraftReview.compare(a, b)
            let review = try #require(result)
            #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(a) → \(b)")
        }
    }
}

@Test func spelledOutVolumesNeedACompleteChangeOfScale() async throws {
    for (a, b) in [
        ("12 liters", "12 gallons"), ("1 litre", "1 gallon"), ("0.5 litres", "0.5 millilitres"),
        ("12 milliliters", "12 L"), ("1 milliliter", "1 liter"), ("１.５ ℓ", "１.５ 加仑"),
        ("1 millilitre", "1 gal")
    ] {
        try await checkLabel(a, b, lead: "Please reserve ", tail: " of water.")
    }
    for (a, b) in [
        ("litres", "liters"), ("milliliter", "millilitre"), ("litre", "L"), ("ℓ", "l"),
        ("litres.md", "gallons.md"), ("liters_old", "gallons_old"), ("literature", "gallons"),
        ("litres/hour", "gallons/hour"), ("milliliters per day", "liters per day")
    ] {
        let value = try await DraftReview.compare("12 " + a, "12 " + b)
        let review = try #require(value)
        #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(a) → \(b)")
    }
}

@Test func ambiguousVolumeLabelsNeedACompleteChangeOfScale() async throws {
    for (a, b) in [
        ("升职", "加仑"), ("上升", "加侖"), ("毫升字样", "加仑字样"), ("公升字样", "加仑"),
        ("Gal Gadot", "L Gadot"), ("gallonage", "L"), ("gal pals", "L pals"),
        ("gal.log", "L.log"), ("gal/notes", "L/notes"), ("gal@a.invalid", "L@a.invalid"),
        ("l", "L"), ("gal", "gallons"), ("加仑", "加侖"), ("l", "s"), ("gal", "g")
    ] {
        for (x, y) in [(a, b), (b, a)] {
            let value = try await DraftReview.compare("12 " + x, "12 " + y)
            let review = try #require(value)
            #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(x) → \(y)")
        }
    }
    let a = "https://example.invalid/p?amount=12gal", b = "https://example.invalid/p?amount=12L"
    let value = try await DraftReview.compare(a, b)
    let review = try #require(value)
    #expect(review.edits.map(\.details) == [[.link, .number]])
    #expect(review.edits.map(\.original) == [a[...]])
    #expect(review.edits.map(\.proposed) == [b[...]])
}

@Test func unchangedAmountsStillExposeChangesOfScaleAndRate() async throws {
    for (old, new) in [
        ("1\u{202f}234,56 EUR", "1\u{202f}234,56 USD"), ("1\u{a0}000 mg", "1\u{a0}000 kg"),
        ("−20°C", "−20°F"), ("25℃", "25℉"), ("4.5 mg/L", "4.5 g/mL"),
        ("25 kg", "25 lb"), ("25 km/h", "25 m/s"), ("25 GB", "25 MB"),
        ("+$25", "-€25"), ("+$25/month", "-€25/year"), ("US$ 25/month", "CA$ 25/year"),
        ("25 USD", "25 EUR"), ("USD 25 per seat", "EUR 25 per user"), ("€30 per month", "€30 per year"),
        ("$1,234.56", "€1,234.56"), ("25美元/月", "25欧元/年"), ("人民币25/月", "人民币25/年")
    ] {
        try await checkLabel(old, new, lead: "Item 1: ", tail: " / Keep")
    }
    try await checkLabel("25分钟", "25小时", lead: "请等待", tail: "再试。")
    try await checkLabel("25美元", "25欧元", lead: "收到", tail: "退款。")
}

@Test func labeledValuesAndNearbyWordsRemainSeparateChoices() async throws {
    let old = ["Send", "Mon, 5 Jan 2026", "9:30 AM (PST)", "28 kg", "today"]
    let new = ["Share", "Thu, 5 Feb 2026", "9:30 PM (EST)", "28 lb", "tomorrow"]
    for gap in [" ", "\t", "\r\n", "\u{2028}"] {
        let result = try await DraftReview.compare(old.joined(separator: gap), new.joined(separator: gap))
        let review = try #require(result)
        try #require(review.edits.count == old.count, "separator \(gap.debugDescription)")
        #expect(review.edits.map(\.details) == [[], .number, .number, .number, []])
        for mask in 0..<(1 << old.count) {
            let keep = Set(old.indices.filter { mask & (1 << $0) != 0 })
            let parts = old.indices.map { keep.contains($0) ? old[$0] : new[$0] }
            let preview = review.preview(rejecting: keep)
            #expect(preview.text.utf8.elementsEqual(parts.joined(separator: gap).utf8))
            for (range, part) in zip(preview.ranges, parts) {
                #expect((preview.text as NSString).substring(with: range).utf8.elementsEqual(part.utf8))
            }
        }
    }
}

@Test func repeatedClocksWithSwappedZonesDoNotLoseTheSecondChoice() async throws {
    let before = "Depart 7:00 AM UTC then arrive 9:00 AM PDT."
    let after = "Depart 7:00 PM PDT then arrive 9:00 PM UTC."
    let result = try await DraftReview.compare(before, after)
    let review = try #require(result)
    #expect(review.edits.map(\.details) == [.number, .number])
    #expect(review.preview(rejecting: [0]).text == "Depart 7:00 AM UTC then arrive 9:00 PM UTC.")
    #expect(review.preview(rejecting: [1]).text == "Depart 7:00 PM PDT then arrive 9:00 AM PDT.")
    #expect(review.preview(rejecting: [0, 1]).text == before)
}

@Test func timeZoneChoicesDoNotDeleteOrDuplicateTheNextSentence() async throws {
    for gap in [" ", "\r\n", "\n", "\t", "\u{2028}"] {
        let before = "At 9:30 AM UTC." + gap + "Call now!"
        for zone in ["", " GMT", " BRT"] {
            let after = "At 9:30 PM" + zone + "!" + gap + "Check later?"
            for (a, b, expected) in [(before, after, "At 9:30 AM UTC!" + gap + "Check later?"),
                                     (after, before, "At 9:30 PM" + zone + "." + gap + "Call now!")] {
                let result = try await DraftReview.compare(a, b)
                let review = try #require(result)
                let marked = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
                #expect(review.preview(rejecting: marked).text.utf8.elementsEqual(expected.utf8))
                #expect(review.edits.allSatisfy { !$0.original.isEmpty && !$0.proposed.isEmpty })
            }
        }
    }
    let result = try await DraftReview.compare("9:30 AM UTC → BRT 10:45 PM", "9:30 PM BRT → UTC 10:45 AM")
    let review = try #require(result)
    #expect(review.edits.map(\.details) == [.number, .number])
    #expect(review.preview(rejecting: [1]).text == "9:30 PM BRT → BRT 10:45 PM")
}

@Test func changingAnOffsetDoesNotHideTheFollowingValue() async throws {
    for zone in ["UTC", "UTC-05:00"] {
        let before = "At 9:30 AM UTC+02:00"
        let after = "At 9:30 PM " + zone
        for (a, b) in [(before, after), (after, before)] {
            for (x, y, flag) in [(" now.", " later.", ReviewDetails()), (".", "!", []), (" 12kg", " 14lb", .number)] {
                let result = try await DraftReview.compare(a + x, b + y)
                let review = try #require(result)
                #expect(review.edits.map(\.details) == [.number, flag])
                #expect(review.preview(rejecting: [0]).text == a + y)
                #expect(review.preview(rejecting: [1]).text == b + x)
                #expect(review.preview(rejecting: [0, 1]).text == a + x)
            }
        }
    }
}

@Test func aWrittenMonthCanChangeWithoutChangingTheDayOrYear() async throws {
    for (a, b) in [
        ("Monday, January 5, 2026", "Thursday, February 5, 2026"),
        ("Mon., January 5, 2026", "Thu., February 5, 2026"),
        ("Monday 5 January 2026", "Thursday 5 February 2026"),
        ("5th January 2026", "5th February 2026"), ("Jan. 5, 2026", "Feb. 5, 2026")
    ] {
        try await checkLabel(a, b, lead: "Meet on ", tail: " at noon.")
    }
}

@Test func plainWordsAndIdentifiersDoNotInheritAdjacentDigits() async throws {
    for (a, b) in [
        ("有25位客户想兑换美元。", "有25位客户想购买美元。"), ("共有25笔订单用美元。", "共有25笔订单付美元。"),
        ("25个人使用美元。", "25个人使用欧元。"), ("上午9点心", "下午9点心"),
        ("9:30 am", "9:30 AM"), ("15:30 AM", "15:30 PM"), ("9:00 AM 11:00", "9:00 PM 11:00"),
        ("Team 1 AM\t8", "Team 1 PM\t8"), ("9:30\nAM", "9:30\nPM"), ("9:30 AM.txt", "9:30 PM.txt"),
        ("7am@ex.invalid", "7pm@ex.invalid"), ("25kg@ex.invalid", "25lb@ex.invalid"), ("25kg.txt", "25lb.txt"),
        ("SKU: USD 25XK", "SKU: EUR 25XK"),
        ("Gate 98\tkg", "Gate 98\tlb"), ("ID-25 kg", "ID-25 lb"), ("25 kg/day", "25 kg/day shipped"),
        ("March 1, 2026", "MARCH 1, 2026"), ("July 2026", "May 2026"), ("May\n1, 2026", "June\n1, 2026")
    ] {
        let result = try await DraftReview.compare(a, b)
        let review = try #require(result)
        #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(a) → \(b)")
    }
}

@Test func labelsNearLongUnicodeContextKeepTheirOriginalBoundaries() async throws {
    let mark = "q" + String(repeating: "\u{301}", count: 53_000)
    for edge in [mark, String(repeating: "🍵\u{200d}🍋草稿", count: 20), String(repeating: "中", count: 75)] {
        try await checkLabel("25 kg", "25 lb", lead: edge + " ", tail: ".")
        try await checkLabel("9:30 AM", "9:30 PM", lead: "At ", tail: " " + edge)
    }
}

@Test func markerBudgetIncludesTwoChangesPerRate() async throws {
    for count in [DraftReview.groupLimit / 2, DraftReview.groupLimit / 2 + 1] {
        let rows = (0..<count).map { "Row\($0) " }
        let before = rows.map { $0 + "$25/month" }.joined(separator: "\r\n")
        let after = rows.map { $0 + "€25/year" }.joined(separator: "\r\n")
        let result = try await DraftReview.compare(before, after)
        let review = try #require(result)
        #expect(review.edits.count == count)
        #expect(review.grouped == (2 * count > DraftReview.groupLimit))
        #expect(review.edits.allSatisfy { $0.details == .number && $0.original == "$25/month" && $0.proposed == "€25/year" })
        #expect(review.preview(rejecting: Set(review.edits.indices)).text.utf8.elementsEqual(before.utf8))
    }
}

@Test func aUnitReplacementCanAddOrRemoveAnInternalSpace() async throws {
    for (a, b) in [
        ("25°C", "25 °F"), ("25 kg", "25lb"), ("25 kg", "25 lb"),
        ("25\u{a0}kg", "25lb"), ("25°C", "25\u{202f}°F"),
        ("25 元/公斤", "25元/斤"), ("25.5元/公斤", "40.7元/斤"),
        ("２５．５元/公斤", "４０．７元/斤"), ("２５．５ kg", "２５．５ lb"),
        ("１，２５０．４０元/公斤", "２，３８０．９５元/斤"),
        ("１，２５０．４０ kg", "１，２５０．４０ lb"),
        ("٢٥٫٥元/公斤", "٤٠٫٧元/斤"), ("١٬٢٥٠٫٤٠ kg", "١٬٢٥٠٫٤٠ lb")
    ] {
        try await checkLabel(a, b, lead: "📦 Cafe\u{301}\r\n报价 ", tail: "。")
    }
    try await checkLabel("２５ kg", "２５ lb", lead: "１，")
    try await checkLabel("25 kg", "25lb", tail: "~30kg")
    for (a, b) in [("Ship 25 kg and 20°C today.", "Pack 25lb or 20 °F later."),
                   ("Pack 25lb or 20 °F later.", "Ship 25 kg and 20°C today.")] {
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        #expect(review.edits.map(\.details) == [[], .number, [], .number, []])
        let expected = a.hasPrefix("Ship") ? "Pack 25 kg or 20°C later." : "Ship 25lb and 20 °F today."
        #expect(review.preview(rejecting: [1, 3]).text.utf8.elementsEqual(expected.utf8))
    }
}

@Test func unchangedIndicesAfterUnitNamesAreOutsideTheEdit() async throws {
    let prefix = "🧾 Cafe\u{301}\r\n数量 25"
    for (a, b, index) in [
        (" kg", "lb", "_0"), ("kg", " lb", "_0"), ("\u{202f}GB", "MB", "_007"),
        (" mm", "\u{a0}cm", "_١٢"), ("W", "kW", "_309")
    ] {
        for (left, right) in [(a, b), (b, a)] {
            let tail = index + "。"
            let value = try await DraftReview.compare(prefix + left + tail, prefix + right + tail)
            let review = try #require(value)
            #expect(review.edits.map(\.details) == [[]])
            #expect(review.edits.map(\.original) == [left[...]])
            #expect(review.edits.map(\.proposed) == [right[...]])
            for chosen in [false, true] {
                let part = chosen ? left : right
                let p = review.preview(rejecting: chosen ? [0] : [])
                #expect(p.text.utf8.elementsEqual((prefix + part + tail).utf8))
                #expect(p.ranges == [NSRange(location: prefix.utf16.count, length: part.utf16.count)])
            }
        }
    }
}

@Test func realReadingsAndChangedOrAmbiguousIndicesStillCarryNumberCues() async throws {
    for (a, b) in [
        ("25 kg", "25lb"), ("25 kg_0", "25 lb_1"), ("25 kg_0", "26 lb_0"),
        ("25 kg_0.csv", "25 lb_0.csv"), ("25 kg_0/row", "25 lb_0/row"),
        ("25 kg_1_2", "25 lb_1_2"), ("25 kg_1x", "25 lb_1x"), ("25 kg_1₂", "25 lb_1₂"),
        ("25 SKU_0", "25 REF_0"), ("9 AM_2", "9 PM_2"), ("kg_7", "lb_7")
    ] {
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        #expect(review.edits.contains { $0.details.contains(.number) }, "\(a) → \(b)")
    }
}

@Test func unitSpacingDoesNotFlagFormattingOrCrossFieldBoundaries() async throws {
    for (a, b) in [
        ("25 kg", "25kg"), ("25°C", "25 °C"), ("25 kg", "25\u{202f}kg"),
        ("25\u{a0}kg", "25 kg"), ("25\tkg", "25lb"), ("25 kg", "25\r\nlb"),
        ("25　kg", "25lb"), ("25 kg.csv", "25lb.csv"), ("25 kg/day", "25lb/file"),
        ("25 orders", "25items"), ("25 克服", "25磅礴"), ("ID-25 kg", "ID-25lb"),
        ("版本１．２．３ kg", "版本１．２．３ lb"), ("25 kg~notes", "25lb~list")
    ] {
        for (old, new) in [(a, b), (b, a)] {
            let value = try await DraftReview.compare(old, new)
            let review = try #require(value)
            #expect(review.edits.allSatisfy { $0.details.isEmpty }, "\(old) → \(new)")
        }
    }
}
