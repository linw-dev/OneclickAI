import Foundation
import OneclickReview
import Testing

private func checkFields(_ old: [String], _ new: [String], separatedBy separator: String) async throws -> DraftReview {
    let before = old.joined(separator: separator), after = new.joined(separator: separator)
    let comparison = try await DraftReview.compare(before, after)
    let review = try #require(comparison)
    try #require(review.edits.count == old.count, "\(before) → \(after)")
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

@Test func aRepeatedUnitCannotConsumeTheNextQuantity() async throws {
    let padding = String(repeating: "x", count: 2_281)
    for gap in ["\n", "\r\n", "\u{85}", "\u{2028}", "\u{2029}"] {
        let a = ["09:15 读", "13:30 细读", "100 毫升", "12 公升" + gap + padding]
        let b = ["09:15 细读", "13:30 读", "100 公升", "12 加侖" + gap + padding]
        for (old, new) in [(a, b), (b, a)] {
            let review = try await checkFields(old, new, separatedBy: gap)
            #expect(review.taskMoves.count == 2)
            #expect(review.edits.map(\.details) == [[], [], .number, .number])
            #expect(review.edits.map(\.line) == [1, 2, 3, 4])
        }
        _ = try await checkFields([padding + gap + "100 毫升", "12 公升"],
                                  [padding + gap + "100 公升", "12 加仑"], separatedBy: gap)
    }
}

@Test func repeatedQuantitiesKeepTheirSlotsAcrossTheColumn() async throws {
    _ = try await checkFields(["Planned", "12磅", "12公斤"], ["Actual", "12公斤", "12克"], separatedBy: "\u{85}")
    let gap = "\u{2029}"
    let old = ["15 欧元", "12 美元", "12 英镑", "15 美元" + gap + "12 美元", "12 加元"]
    let new = ["15 加元", "12 欧元", "12 美元", "15 英镑" + gap + "12 美元", "12 美元"]
    _ = try await checkFields(old, new, separatedBy: gap)
}

@Test func unchangedReadingsAndTaskTitlesKeepTheirRoles() async throws {
    let column = "\n100 毫升\n12 公升\n"
    let comparison = try await DraftReview.compare("Before" + column + "After", "New" + column + "End")
    let review = try #require(comparison)
    #expect(review.edits.map(\.line) == [1, 4])
    #expect(review.edits.map(\.details) == [[], []])
    #expect(review.preview(rejecting: [1]).text == "New" + column + "After")
    let tasks = try await checkFields(["09:15 升", "13:30 加仑"], ["09:15 加仑", "13:30 升"], separatedBy: "\n")
    #expect(tasks.taskMoves.count == 2)
    #expect(tasks.edits.map(\.details) == [[], []])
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

@Test func rowNumbersStayOutOfReorderedTasks() async throws {
    for separator in ["\n", "\t", "\r\n", "\u{2029}"] {
        for tasks in [
            ["Draft API integration", "Final budget review"], ["Check delivery status", "Ship today"],
            ["编写接口文档", "复核费用清单"], ["Réviser les dépenses", "Préparer les factures"]
        ] {
            let review = try await checkFields(["1. " + tasks[0], "2. " + tasks[1]],
                                               ["1. " + tasks[1], "2. " + tasks[0]], separatedBy: separator)
            #expect(review.edits.allSatisfy { $0.details.isEmpty })
        }
    }
}

@Test func reflowingAValueAcrossTheSameGapKeepsEveryCopy() async throws {
    for (before, after, fact) in [
        ("Please send\n12 parcels", "Send 12\nparcels today", "12"),
        ("Call Alice\n9:00 today", "Call 9:00\ntoday please", "9:00"),
        ("The owner is\nJamie", "Please contact Jamie\ntoday", "Jamie"),
        ("请留出\n15分钟", "留出15\n分钟吧", "15")
    ] {
        let value = try await DraftReview.compare(before, after)
        let review = try #require(value)
        #expect(review.edits.allSatisfy { $0.details.isEmpty })
        try #require(review.edits.count < 8)
        for mask in 0..<(1 << review.edits.count) {
            let keep = Set(review.edits.indices.filter { mask & (1 << $0) != 0 })
            let result = review.preview(rejecting: keep)
            #expect(result.text.components(separatedBy: fact).count == 2)
        }
    }
}

@Test func displacedValuesAndChangedUnitsStayInTheirOwnCells() async throws {
    for separator in ["\n", "\r\n", "\u{85}", "\u{2028}"] {
        let values = try await checkFields(["100 毫升", "30 公里"], ["0.1 公升", "30000 米"], separatedBy: separator)
        #expect(values.edits.map(\.details) == [.number, .number])
        let shifted = try await checkFields(["10", "20", "30"], ["20", "30", "40"], separatedBy: separator)
        #expect(shifted.edits.map(\.line) == [1, 2, 3])
    }
    let clocks = try await checkFields(["March", "9:00", "April", "11:00"], ["May", "11:00", "June", "9:00"],
                                       separatedBy: "\t")
    #expect(clocks.edits.map(\.details) == [[], .number, [], .number])
    for gap in [" 至 ", "，", " | "] {
        _ = try await checkFields(["3 千米", "4 千码"], ["4 千码", "3 千米"], separatedBy: gap)
    }
}

@Test func tabSpacingWithinAValueSurvivesLabelsAndAnnotations() async throws {
    for (a, b) in [
        ("1. AM\t09:00", "1. PM\t03:00"), ("Invoice #4 USD\t12.40", "Invoice #4 EUR\t24.90"),
        ("1. 12\tkg (2 boxes)", "1. 24\tlb (2 boxes)"), ("6. 20\t°C (ref 3)", "6. 68\t°F (ref 3)"),
        ("Set 36\tkm/h on route 3", "Set 10\tm/s on route 3"), ("3. 美元\t12", "3. 欧元\t24")
    ] {
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        #expect(review.edits.map(\.details) == [.number])
        #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(a.utf8))
    }
}

@Test func aRepeatedSeparatorCannotHideTheEndOfALinkOrNumber() async throws {
    for separator in ["; ", " | ", "\n", "\t", "\r\n"] {
        let old = ["A", "https://x.invalid/B"], new = ["B", "https://x.invalid/A"]
        let review = try await checkFields(old, new, separatedBy: separator)
        #expect(review.edits.map(\.details) == [[], .link])
        #expect(review.edits.last?.original == "https://x.invalid/B")
        #expect(review.preview(rejecting: [1]).text == "B" + separator + old[1])
        let numbers = try await checkFields(["1", "12"], ["2", "11"], separatedBy: separator)
        #expect(numbers.edits.map(\.original) == ["1", "12"])
    }
}

@Test func embeddedSeparatorsStayInsideAddressTokens() async throws {
    for separator in [";", "|"] {
        let root = "https://x.invalid/"
        let before = "A \(root)a\(separator)B \(root)b", after = "B \(root)b\(separator)A \(root)a"
        let value = try await DraftReview.compare(before, after)
        let review = try #require(value)
        try #require(review.edits.count < 8)
        let links = Set((before + " " + after).split(separator: " ").filter { $0.hasPrefix(root) })
        for mask in 0..<(1 << review.edits.count) {
            let keep = Set(review.edits.indices.filter { mask & (1 << $0) != 0 })
            let words = review.preview(rejecting: keep).text.split(separator: " ").dropFirst()
            #expect(words.count == 2 && words.allSatisfy(links.contains))
        }
    }
}

@Test func reusedValuesStaySelectableInTheirOriginalPositions() async throws {
    let a = "https://one.invalid/a", b = "https://two.invalid/b"
    let c = "https://three.invalid/c", d = "https://four.invalid/d"
    for gap in [" | ", ", ", "；", "\n"] {
        _ = try await checkFields(["10", "20", "30"], ["20", "30", "40"], separatedBy: gap)
    }
    let links = try await checkFields([a, b, c], [b, c, d], separatedBy: " | ")
    #expect(links.edits.map(\.details) == [.link, .link, .link])
    let builds = try await checkFields(["v2.3.0", "v5.4.1"], ["v5.4.1", "v2.3.0"], separatedBy: " → ")
    #expect(builds.edits.map(\.details) == [.number, .number])
    for gap in [" to ", " through ", " – ", "\n"] {
        let clocks = try await checkFields(["10:00 am", "12:20 pm"], ["3:45 pm", "9:10 am"], separatedBy: gap)
        #expect(clocks.edits.map(\.details) == [.number, .number])
    }
}

@Test func aRepeatedReadingDoesNotPullItsNewUnitsIntoAnotherColumn() async throws {
    let old = ["+10.4°C/h", "-12.0°C/h", "+14.1°C/h"]
    let new = ["-12.0°F/min", "+14.1°F/min", "+20.1°F/min"]
    for gap in ["\t", "\r\n", "\u{2028}"] {
        let values = try await checkFields(old, new, separatedBy: gap)
        #expect(values.edits.map(\.details) == [.number, .number, .number])
        #expect(values.edits.map(\.line) == (gap == "\t" ? [1, 1, 1] : [1, 2, 3]))
    }
}

@Test func dateTimeAndPriceChecksLeaveUnrelatedChoicesAlone() async throws {
    for (a, b, gap, c, d) in [
        ("2026 / 10 / 20", "2027 / 11 / 16", " at ", "08:30", "12:16"),
        ("2026", "2027", " / 45 / ", "12", "23"), ("2026", "2027", " / 03 /\t", "12", "23"),
        ("13", "15", " UTC", "+03", "+04"), ("11:30", "12:30", " GMT ", "+2 kg", "+5 kg"),
        ("12:30", "13:45", "\nUTC", "+03:00", "+09:30"),
        ("Mar", "Aug", " 34, ", "2025", "2027"), ("04", "09", " May ", "09:00", "10:30"),
        ("12", "13", " / ", "hour", "day"), ("£12", "£13", " / ", "file", "unit"),
        ("€1", "€2", " 050 ", "305%", "620%"), ("2", "3", " 元 ", "15分钟", "25分钟"),
        ("SKU-123", "SKU-456", "-", "US$100", "CA$500"),
        ("SKU-123-A", "SKU-456-B", " ", "draft", "checked")
    ] {
        _ = try await checkFields([a, c], [b, d], separatedBy: gap)
    }
}

@Test func aStandaloneLinkCanBeKeptWithoutLosingEitherDescription() async throws {
    for separator in [" ", "\u{202f}", "\t", "\n"] {
        let old = ["Earlier notes", "https://draft.invalid/a", "readme"]
        let new = ["New agenda", "https://ready.invalid/b", "version"]
        let result = try await checkFields(old, new, separatedBy: separator)
        #expect(result.edits.map(\.details) == [[], .link, []])
    }
}

@Test func rotatingThreeValuesPreservesAllThreeSlots() async throws {
    for separator in ["\n", "\r\n", "\u{2028}", "\t"] {
        for old in [["10", "11", "12"], ["10:00", "11:00", "12:00"], ["10°C", "11°C", "12°C"]] {
            for new in [[old[1], old[2], old[0]], [old[2], old[0], old[1]]] {
                let review = try await checkFields(old, new, separatedBy: separator)
                #expect(review.edits.map(\.details) == [.number, .number, .number])
            }
        }
    }
}

@Test func ratesAndDimensionsDoNotTakeUnrelatedWordsOrCounts() async throws {
    for (a, b, gap, c, d) in [
        ("3", "5", " 元/", "天才", "月薪"), ("3", "5", " 元/", "次数", "小时数"),
        ("12", "15", " L/", "item", "week"), ("6", "7", " m³ / ", "monitor", "memory"),
        ("USD45", "USD65", " / ", "team10", "team15"), ("€25", "€18", " / ", "monthly", "daily"),
        ("5", "6", "\tL\n/", "h", "min"), ("26", "42", " 元/\t", "人", "份"),
        ("5", "12", " × ", "4 USD", "8 USD"), ("5", "12", " x ", "4 pages", "8 pages"),
        ("8 × 10 mm", "13 × 9 mm", " · ", "45 copies", "60 copies"),
        ("£3/kg", "£4/item", " · ", "1.5 m³/h", "30 L/min")
    ] {
        _ = try await checkFields([a, c], [b, d], separatedBy: gap)
    }
}

@Test func changingTheWordCountDoesNotJoinAValueToTheNextParagraph() async throws {
    for gap in ["\n", "\n\n", "\r\n\r\n", "\u{2028}", "\u{2029}", " \n  "] {
        for (a, b) in [
            ("Let the editor know when the test begins.", "Tell the editor when the test begins."),
            ("确认联系人。", "请确认联系人。"), ("See attached.", "Review all the documents.")
        ] {
            for (first, second) in [(a, b), (b, a)] {
                let original = "Draft notes:\nTickets: 4" + gap + first
                let proposal = "Updated project notes:\nTickets: 6" + gap + second
                let value = try await DraftReview.compare(original, proposal)
                let result = try #require(value)
                let flagged = result.edits.filter { !$0.details.isEmpty }
                #expect(flagged.map(\.original) == ["4"])
                let keep = Set(flagged.map(\.id))
                let expected = "Updated project notes:\nTickets: 4" + gap + second
                #expect(result.preview(rejecting: keep).text.utf8.elementsEqual(expected.utf8))
            }
        }
    }
}

@Test func changingScaleSpacingDoesNotHideOrFlagNeighboringWordsAndAmounts() async throws {
    for gap in [" ", "\u{a0}", "\u{202f}"] {
        for mark in ["%", "％", "‰"] {
            let old = ["Discount", "−1.25" + mark, "ends", "$10"]
            let new = ["Offer", "−1.25" + gap + mark, "starts", "$20"]
            for (a, b) in [(old, new), (new, old)] {
                let review = try await checkFields(a, b, separatedBy: " ")
                #expect(review.edits.map(\.details) == [[], [], [], .number])
                #expect(review.edits[1].original.allSatisfy { $0.isWhitespace })
                #expect(review.edits[1].proposed.allSatisfy { $0.isWhitespace })
            }
        }
    }
    let prices = try await checkFields(["$10", "5%", "25%"], ["$20", "5 %", "30 %"], separatedBy: " ")
    #expect(prices.edits.map(\.details) == [.number, [], .number])
}

@Test func orderAndScaleChangesLeaveTheSurroundingFieldsSelectable() async throws {
    for (old, new, flags) in [
        (["Ship", "PO-123-A", "now"], ["Send", "SO-123-B", "later"], [[], .number, []]),
        (["Ship", "PO-123-A", "now"], ["Send", "SO-123", "later"], [[], .number, []]),
        (["Ship", "PO-123-A", "now"], ["Send", "SO-456-B", "later"], [[], .number, []]),
        (["Save", "10 %", "today"], ["Earn", "10 ‰", "tomorrow"], [[], .number, []]),
        (["Save", "10 %", "today"], ["Earn", "10", "tomorrow"], [[], .number, []]),
        (["$10", "PO-123-A", "5 %"], ["$20", "SO-123-B", "5 ‰"], [.number, .number, .number]),
        (["PO-123-A", "PO-456-B"], ["SO-123-C", "SO-456-D"], [.number, .number]),
        (["PO-123-A", "US$100"], ["SO-123-B", "CA$500"], [.number, .number]),
        (["5 %", "$10"], ["5", "$20"], [.number, .number])
    ] as [([String], [String], [ReviewDetails])] {
        for (a, b) in [(old, new), (new, old)] {
            let review = try await checkFields(a, b, separatedBy: " ")
            #expect(review.edits.map(\.details) == flags)
        }
    }
    let han = try await checkFields(["预计", "PO-123-A", "发货"], ["实际", "SO-123-B", "收货"], separatedBy: "")
    #expect(han.edits.map(\.details) == [[], .number, []])
}

@Test func anIsolatedPercentMarkCannotJumpToTheNextAmount() async throws {
    let edge = String(repeating: "🛶 e\u{301}\r\n", count: 75)
    for gap in [" ", " | ", "\t", "\r\n", "\u{2028}"] {
        for (one, two, flags) in [
            (["10%", "15 %"], ["10 %", "15 ‰"], [[], .number]),
            (["5 %", "10%"], ["5", "10 %"], [.number, []]),
            (["SO-456", "10%"], ["SO-456-AB", "10 %"], [.number, []]),
            (["10%", "10 %" + edge], ["10 %", "20 %" + edge], [[], .number])
        ] as [([String], [String], [ReviewDetails])] {
            for (a, b) in [(one, two), (two, one)] {
                let review = try await checkFields(a, b, separatedBy: gap)
                #expect(review.edits.map(\.details) == flags)
                #expect(review.edits.map(\.line) == [1, gap.first?.isNewline == true ? 2 : 1])
            }
        }
    }
    let front = try await checkFields([edge + "10 %", "10%"], [edge + "10 ‰", "10 %"], separatedBy: " ")
    #expect(front.edits.map(\.details) == [.number, []])
}

@Test func aPriceCanRepeatTheDigitsOfAnAdjacentPercentage() async throws {
    for (x, y) in [
        ("$10", "$20"), ("US$10", "CA$20"), ("USD 10", "EUR 20"), ("10 €", "20 €"),
        ("−$10", "+$20"), ("$-10", "$+20"), ("−USD 10", "+EUR 20"), ("-10 €", "+20 €"),
        ("−10.50", "+20.50"), ("10.50", "20.50")
    ] {
        for (a, b, flags) in [
            (["Save", "10%", "now", x], ["Earn", "10 %", "later", y], [[], [], [], .number]),
            (["Save", x, "now", "10%"], ["Earn", y, "later", "10 %"], [[], .number, [], []]),
            (["10 %", x], ["10", y], [.number, .number])
        ] as [([String], [String], [ReviewDetails])] {
            for (old, new) in [(a, b), (b, a)] {
                let review = try await checkFields(old, new, separatedBy: " ")
                #expect(review.edits.map(\.details) == flags)
            }
        }
    }
}

@Test func aNewHeadingDoesNotConcealAnUnchangedSerialOrPercentageNumber() async throws {
    for (a, b) in [("PO-123-A", "SO-123-B"), ("5 %", "5 ‰"), ("10 %", "10")] {
        let result = try await DraftReview.compare("Estimate " + a, "🧭 Summary\r\nEstimate " + b)
        let review = try #require(result)
        #expect(review.edits.map(\.details) == [[], .number])
        #expect(review.preview(rejecting: [1]).text == "🧭 Summary\r\nEstimate " + a)
        #expect(review.preview(rejecting: [0]).text == "Estimate " + b)
    }
}

@Test func percentageSpacingAndOuterPaddingRemainSeparateFromPrices() async throws {
    for (a, b, flags) in [
        (["", "10%", " ", "$10", ""], [" ", "10 %", "  ", "$20", "\t"], [[], [], [], .number, []]),
        (["10%", " $10", " plus ", "$20", ""], ["10 %", " $20", " and ", "$30", " "], [[], .number, [], .number, []])
    ] as [([String], [String], [ReviewDetails])] {
        for (old, new) in [(a, b), (b, a)] {
            let review = try await checkFields(old, new, separatedBy: "")
            #expect(review.edits.map(\.details) == flags)
        }
    }
}

@Test func aSpaceAtTheEndOfALinkStillNeedsReview() async throws {
    let url = "https://example.invalid/" + String(repeating: "x", count: 120) + "/10"
    let before = [url + "%", "10%"], after = [url + " %", "10 %"]
    for (a, b) in [(before, after), (after, before)] {
        let review = try await checkFields(a, b, separatedBy: " and ")
        #expect(review.edits[0].details.contains(.link))
        #expect(review.edits[1].details.isEmpty)
    }
}
