import Foundation
import OneclickReview
import Testing

private func compare(_ original: String, _ proposal: String) async throws -> DraftReview {
    let value = try await DraftReview.compare(original, proposal)
    let review = try #require(value)
    let rejected = Set(review.edits.indices)
    #expect(review.preview().text.utf8.elementsEqual(proposal.utf8))
    #expect(review.preview(rejecting: rejected).text.utf8.elementsEqual(original.utf8))
    return review
}

@Test func preserveTheCompleteGapAndEveryLineSeparatorAcrossSharedEdges() async throws {
    let edge = String(repeating: "A\r\nB\nC\u{85}D\u{2028}E\u{2029}F\u{b}G\u{c}H\r", count: 91)
    let line = 1 + edge.filter(\.isNewline).count
    for separator in ["", "\r\n", "\n", "\u{85}", "\u{2029}", "\u{b}"] {
        let prefix = edge + "a" + separator
        let review = try await compare(prefix + "   \t  b" + edge, prefix + "   \t b" + edge)
        let edit = try #require(review.edits.first)
        #expect(review.edits.count == 1)
        #expect(edit.line == line + separator.count)
        #expect(edit.original == "   \t  " && edit.proposed == "   \t ")
        #expect(review.preview().ranges == [NSRange(location: prefix.utf16.count, length: 5)])
    }
}

@Test func unicodeLineBreaksLeaveBothNumberedTasksSelectableAfterLongNotes() async throws {
    for gap in ["\u{85}", "\u{2028}", "\u{2029}"] {
        let head = String(repeating: "xx" + gap, count: 508)
        let tail = gap + String(repeating: "z", count: 3_250)
        let first = "Book the blue room", second = "Call the blue team"
        func list(_ x: String, _ y: String) -> String {
            head + "１．" + x + gap + "２．" + y + tail
        }
        let review = try await compare(list(first, second), list(second, first))
        try #require(review.edits.map(\.line) == [509, 510])
        #expect(review.edits.allSatisfy { $0.details.isEmpty })
        #expect(review.taskMoves.map(\.proposedID) == [1, 0])
        #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(list(first, first).utf8))
        #expect(review.preview(rejecting: [1]).text.utf8.elementsEqual(list(second, second).utf8))
    }
}

@Test func unicodeBreaksKeepWholeValuesAndWhitespaceBetweenUnspacedLines() async throws {
    let fields: [(String, String, ReviewDetails)] = [
        ("15:00", "16:00", .number), ("12\u{202f}340.50", "12\u{202f}540.50", .number),
        ("https://a.invalid/unit", "https://b.invalid/unit", .link), ("  \t   ", "  \t ", [])
    ]
    for gap in ["\u{85}", "\u{2028}", "\u{2029}"] {
        let head = String(repeating: "📎" + gap, count: 211)
        let tail = gap + String(repeating: "z", count: 1_200)
        for (x, y, cue) in fields {
            let review = try await compare(head + x + tail, head + y + tail)
            try #require(review.edits.map(\.line) == [212])
            #expect(review.edits[0].original.utf8.elementsEqual(x.utf8))
            #expect(review.edits[0].proposed.utf8.elementsEqual(y.utf8))
            #expect(review.edits[0].details == cue)
            #expect(review.preview().ranges == [NSRange(location: head.utf16.count, length: y.utf16.count)])
        }
    }
}

@Test func isolatedValuesKeepOffsetsBesideInventoryCodesAndHanLabels() async throws {
    let amounts = [("07:35", "06:00"), ("2026年12月17", "2027年1月12"), ("12\u{202f}340.50", "12\u{202f}540.50")]
    for gap in ["\u{85}", "\u{2028}", "\u{2029}"] {
        for (left, right) in [("SKU-1001", "仓位1001"), ("仓位1001", "SKU-1001")] {
            let head = String(repeating: left + gap, count: 83)
            let tail = String(repeating: gap + right, count: 74)
            let offset = head.utf16.count
            for (x, y) in amounts {
                let review = try await compare(head + x + tail, head + y + tail)
                try #require(review.edits.map(\.line) == [84])
                #expect(review.edits[0].original == x && review.edits[0].proposed == y)
                #expect(review.edits[0].details == .number)
                #expect(review.preview().ranges == [NSRange(location: offset, length: y.utf16.count)])
                #expect(review.preview(rejecting: [0]).ranges == [NSRange(location: offset, length: x.utf16.count)])
            }
            // A narrow no-break space can also separate two independent fields.
            let pair = try await compare(head + "07:35\u{202f}123" + tail, head + "06:00\u{202f}456" + tail)
            #expect(pair.edits.map(\.line) == [84, 84])
            #expect(pair.edits.map(\.details) == [.number, .number])
            #expect(pair.preview(rejecting: [0]).text == head + "07:35\u{202f}456" + tail)
            #expect(pair.preview(rejecting: [1]).text == head + "06:00\u{202f}123" + tail)
        }
    }
}

@Test func mixedRowsRetainTheContextNeededForACompleteDecision() async throws {
    for gap in ["\u{85}", "\u{2028}", "\u{2029}"] {
        let tasks = String(repeating: "x", count: 530) + gap + "SKU 1001" + gap
        let amounts = String(repeating: "1", count: 525) + gap + "1001" + gap
        for (head, next, x, y) in [
            (tasks, "1001 1001", "09:15 读", "13:30 细读"), (amounts, "1001 Stock", "12公升", "12")
        ] {
            let tail = gap + next + gap + String(repeating: "y", count: 530)
            let review = try await compare(head + x + tail, head + y + tail)
            try #require(review.edits.map(\.line) == [3])
            #expect(review.edits[0].original == x && review.edits[0].proposed == y)
            #expect(review.edits[0].details == .number)
            #expect(review.preview().ranges == [NSRange(location: head.utf16.count, length: y.utf16.count)])
        }
    }
}

@Test func preferEarlierMatchesWhenOneRepeatedWordFitsTheSharedSuffix() async throws {
    let echo = String(repeating: "echo ", count: 180)
    let review = try await compare("start " + echo, "start  echo " + echo)
    #expect(review.edits.map(\.original) == [" ", ""])
    #expect(review.edits.map(\.proposed) == ["  ", "echo "])
    #expect(review.preview().ranges.last == NSRange(location: 7 + echo.utf16.count, length: 5))
    #expect(review.preview(rejecting: [0]).text == "start echo " + echo)
    let reverse = try await compare("start  echo " + echo, "start " + echo)
    #expect(reverse.edits.map(\.original) == ["  ", "echo "])
    #expect(reverse.edits.map(\.proposed) == [" ", ""])
}

@Test func retainWholeDetailsInLongUnspacedText() async throws {
    let edge = String(repeating: "审阅这篇文章时保留原始时间。", count: 80)
    for (a, b) in [
        ("上午09:00", "下午01:00"), ("2026年12月23", "2027年11月24"),
        ("11\u{202f}345.67", "12\u{202f}765.80")
    ] {
        let value = try await compare(edge + a + edge, edge + b + edge)
        #expect(value.edits.map(\.original) == [Substring(a)])
        #expect(value.edits.map(\.proposed) == [Substring(b)])
        #expect(value.edits.map(\.details) == [.number])
        let context = try #require(value.context(for: 0))
        #expect(context.left == edge.suffix(20) && context.right == edge.prefix(20))
    }
    let path = String(repeating: "文本", count: 140)
    let lead = "https://docs.invalid/" + path
    let link = try await compare(lead + "旧" + path, lead + "新" + path)
    #expect(link.edits.map(\.details) == [.link])
    #expect(link.edits.first?.original == Substring(lead + "旧" + path))
}

@Test func keepUnicodeSpellingAndPreviewOffsetsAroundTheTrimPoint() async throws {
    let shared = String(repeating: "👩🏽‍💻\r\n\u{600} 甲\u{301}乙 🇳🇱", count: 70)
    for join in [" ", "\t", "\r\n", "\u{600} ", "甲", "甲\u{301}"] {
        let prefix = shared + join
        let original = prefix + "é" + shared
        let changed = prefix + "e\u{301}" + shared
        let value = try await compare(original, changed)
        #expect(value.edits.count == 1)
        for rejecting: Set<Int> in [[], [0]] {
            let preview = value.preview(rejecting: rejecting)
            let range = try #require(preview.ranges.first)
            let edit = try #require(value.edits.first)
            let selected = (preview.text as NSString).substring(with: range)
            let expected = rejecting.isEmpty ? edit.proposed : edit.original
            #expect(selected.utf8.elementsEqual(expected.utf8))
        }
    }
}

@Test func previewMatchesUTF16AcrossEveryByteAlignment() async throws {
    // Place each scalar width on both sides of an eight-byte boundary.
    let scalars = "\u{0}\u{7f}\u{80}\u{7ff}\u{800}\u{d7ff}\u{e000}\u{ffff}\u{10000}\u{10ffff}👩🏽‍💻e\u{301}\r\n"
    for leading in 0..<8 {
        for trailing in 0..<8 {
            let body = String(repeating: "x", count: leading) + scalars + String(repeating: "y", count: trailing)
            let insertion = try await compare("", body)
            #expect(insertion.preview().ranges == [NSRange(location: 0, length: body.utf16.count)])
            #expect(insertion.preview(rejecting: [0, .max]).ranges == [NSRange()])
            let deletion = try await compare(body, "")
            #expect(deletion.preview(rejecting: [0]).ranges == [NSRange(location: 0, length: body.utf16.count)])
            #expect(deletion.preview().ranges == [NSRange()])

            let prefix = body + " start "
            let middle = " end " + body + " next "
            let view = try await compare(prefix + "old" + middle + "now", prefix + "newer" + middle + "then")
            try #require(view.edits.count == 2)
            let mixed = view.preview(rejecting: [1, .max])
            #expect(mixed.text.utf8.elementsEqual((prefix + "newer" + middle + "now").utf8))
            #expect(mixed.ranges == [
                NSRange(location: prefix.utf16.count, length: 5),
                NSRange(location: prefix.utf16.count + 5 + middle.utf16.count, length: 3)
            ])
        }
    }
}

@Test func lineNumbersMatchCharacterBoundariesAtAllWordOffsets() async throws {
    let separators = ["\r\n", "\n", "\r", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}"]
    // Include near misses with the same UTF-8 prefixes and adjacent CRLFs.
    let noise = "\u{84}\u{86}\u{2027}\u{202a}\u{200d}☕️\r\r\n\n"
    for i in 0..<8 {
        for j in 0..<8 {
            let head = String(repeating: "x", count: i)
            let tail = String(repeating: "y", count: j)
            let prefix = separators.map { head + $0 + tail + noise }.joined()
            let gap = " and " + String(repeating: "\r\n", count: i) + head + separators[j] + tail + " "
            let value = try await compare(prefix + "old" + gap + "now", prefix + "new" + gap + "then")
            let first = 1 + prefix.filter(\.isNewline).count
            #expect(value.edits.map(\.line) == [first, first + gap.filter(\.isNewline).count])
            #expect(value.preview().ranges == [
                NSRange(location: prefix.utf16.count, length: 3),
                NSRange(location: prefix.utf16.count + 3 + gap.utf16.count, length: 4)
            ])
        }
    }
}

@Test func distantValuesRetainTheirLineNumbersFlagsAndMixedPreview() async throws {
    let block = String(repeating: "Call the team 👩🏽‍💻 e\u{301}\r\n请复查草稿。\u{2028}", count: 200)
    let old = ["15:00", "https://one.invalid/草稿", "é", "🙋🏻‍♂️"]
    let new = ["16:30", "https://two.invalid/提交", "e\u{301}", "👩🏻‍🎨"]
    let separator = " start " + block + " end "
    let before = old.joined(separator: separator), after = new.joined(separator: separator)
    let review = try await compare(before, after)
    try #require(!review.grouped && review.edits.count == 4)
    #expect(review.edits.map(\.line) == [1, 401, 801, 1201])
    #expect(review.edits.map(\.details) == [.number, .link, [], []])
    for mask in 0..<16 {
        let ids = Set(old.indices.filter { mask & (1 << $0) != 0 })
        let preview = review.preview(rejecting: ids)
        let actual = preview.text as NSString
        let chosen = old.indices.map { ids.contains($0) ? old[$0] : new[$0] }
        #expect(preview.text.utf8.elementsEqual(chosen.joined(separator: separator).utf8))
        for edit in review.edits {
            #expect(actual.substring(with: preview.ranges[edit.id]).utf8.elementsEqual(chosen[edit.id].utf8))
        }
    }
}

@Test func distantChangesRespectAmbiguousTokenMatchesAndWhitespace() async throws {
    let repeated = String(repeating: "old pen held in the crowd\n", count: 200)
    let ambiguous = try await compare("old " + repeated + "head", "new " + repeated + "tail")
    // The first "old" aligns with the next occurrence in the proposal.
    #expect(ambiguous.edits.map(\.original) == ["", "old ", "head"])
    #expect(ambiguous.edits.map(\.proposed) == ["new ", "", "tail"])
    #expect(ambiguous.edits.map(\.line) == [1, 1, 201])

    let block = String(repeating: "abc 123 xYz 👨‍👩‍👧‍👦\r\n", count: 130)
    let space = try await compare("A " + block + "   b", "B " + block + "  b")
    #expect(space.edits.map(\.original) == ["A", "   "])
    #expect(space.edits.map(\.proposed) == ["B", "  "])
    #expect(space.preview(rejecting: [1]).text.utf8.elementsEqual(("B " + block + "   b").utf8))
}

@Test func longUnspacedProseKeepsLinksIntactAndDistantChangesSeparate() async throws {
    let body = String(repeating: "单", count: 40_000)
    let value = try await compare("甲\(body)乙", "丙\(body)丁")
    #expect(!value.grouped && value.edits.map(\.original) == ["甲", "乙"])
    #expect(value.preview(rejecting: [1]).text == "丙\(body)乙")
    let path = String(repeating: "查收本周文档", count: 700)
    let old = "https://one.invalid/" + path + "甲", new = "https://two.invalid/" + path + "乙"
    let link = try await compare(old + "\nstart 09:00", new + "\nstart 10:00")
    #expect(link.edits.map(\.details) == [.link, .number])
    #expect(link.edits.first?.original == Substring(old))
    #expect(link.preview(rejecting: [0]).text == old + "\nstart 10:00")
}

@Test func editsBeyondTheWindowLimitKeepTheSameChoices() async throws {
    let block = String(repeating: "abc x y z 甲乙丙\n", count: 110)
    for n in [2, 3, 8, 9] {
        let gap = " " + block + " "
        let before = Array(repeating: "old", count: n).joined(separator: gap)
        let after = Array(repeating: "revised", count: n).joined(separator: gap)
        let review = try await compare(before, after)
        #expect(!review.grouped && review.edits.count == n)
        #expect(review.edits.map(\.line) == (0..<n).map { 1 + $0 * 110 })
        let keep = Set((0..<n).filter { $0.isMultiple(of: 2) })
        let chosen = (0..<n).map { keep.contains($0) ? "old" : "revised" }
        #expect(review.preview(rejecting: keep).text == chosen.joined(separator: gap))
    }
}
