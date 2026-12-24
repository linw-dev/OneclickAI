import Foundation
import OneclickReview
import Testing

private func review(_ before: String, _ after: String) async throws -> DraftReview {
    let value = try await DraftReview.compare(before, after)
    let review = try #require(value)
    let none = Set(review.edits.map(\.id))
    #expect(review.preview().text.utf8.elementsEqual(after.utf8))
    #expect(review.preview(rejecting: none).text.utf8.elementsEqual(before.utf8))
    return review
}

@Test func reviewPreservesPunctuationUnicodeAndOriginalBytes() async throws {
    let samples = ["", " \r\n ", "👩🏽‍💻", "🌱", "e\u{301}", "é", "\u{0}", "\u{85}", "hello 世界", "👨‍👩‍👧‍👦", "同\n一", "\"A\""]
    for first in samples {
        for second in samples {
            let value = try await review(first, second)
            #expect(value.edits.isEmpty == first.utf8.elementsEqual(second.utf8))
        }
    }
    let emoji = try await review("Test 👩🏽‍💻.", "Test 👩🏼‍💻.")
    #expect(emoji.edits.first?.original.contains("👩🏽‍💻") == true)
    #expect(emoji.edits.first?.proposed.contains("👩🏼‍💻") == true)
}

@Test func reviewKeepsIndividualEditsAndRestoresOriginalLineBreaks() async throws {
    let draft = "First    line.\r\nNext   one.\n\n请在\n周五前提交。"
    let proposal = "First line.\r\nNext one.\n\n请在周五前提交。"
    let value = try await review(draft, proposal)
    #expect(value.edits.map(\.line) == [1, 2, 4])
    #expect(!value.grouped)
    #expect(value.edits.last?.original == "\n" && value.edits.last?.proposed == "")
    #expect(value.preview(rejecting: [0, 2]).text == "First    line.\r\nNext one.\n\n请在\n周五前提交。")
    let edit = try #require(value.edits.first)
    let context = try #require(value.context(for: edit.id))
    #expect(context.left == "First" && context.right.hasPrefix("line."))
    let rewrite = try await review("Send the draft by Friday.", "Share the prototype by Monday.")
    #expect(rewrite.edits.count == 3)
    #expect(rewrite.preview(rejecting: [2]).text == "Share the prototype by Friday.")
}

@Test func reviewBoundsDenseAndUnrelatedChanges() async throws {
    let spacing = try await review(String(repeating: "项   目\n", count: 5_000), String(repeating: "项 目\n", count: 5_000))
    #expect(spacing.grouped && spacing.edits.count <= DraftReview.groupLimit)
    let rewrite = try await review(String(repeating: "甲", count: 12_000), String(repeating: "乙", count: 12_000))
    #expect(rewrite.grouped && rewrite.edits.count == 1)
    let limit = String(repeating: "a", count: DraftReview.byteLimit)
    #expect(DraftReview.supported(limit, limit))
    let large = try await DraftReview.compare(limit, limit + "!")
    #expect(large == nil)
}

@Test func reviewSeparatesDistantEditsAcrossRepeatedUnicodeText() async throws {
    let body = String(repeating: "一行 👩🏽‍💻 e\u{301}\r\n", count: 3_000)
    let value = try await review("old\n\(body)tomorrow", "new\n\(body)today")
    try #require(!value.grouped)
    #expect(value.edits.map(\.line) == [1, 3_002])
    #expect(value.preview(rejecting: [0]).text.utf8.elementsEqual("old\n\(body)today".utf8))
    #expect(value.preview(rejecting: [1]).text.utf8.elementsEqual("new\n\(body)tomorrow".utf8))
}

@Test func reviewAlignsInsertionsAndDeletionsWithoutChangingSharedBytes() async throws {
    let first = String(repeating: "甲乙", count: 2_000)
    let second = String(repeating: "申酉", count: 1_000)
    let draft = "前\(first)🙂\(second)结尾"
    let proposal = "\(first)👨‍👩‍👧‍👦\(second)!"
    let value = try await review(draft, proposal)
    try #require(!value.grouped)
    #expect(value.edits.map(\.original) == ["前", "🙂", "结尾"])
    #expect(value.edits.map(\.proposed) == ["", "👨‍👩‍👧‍👦", "!"])
    #expect(value.preview(rejecting: [0, 2]).text == "前\(first)👨‍👩‍👧‍👦\(second)结尾")
    #expect(value.preview(rejecting: []).ranges.first == NSRange(location: 0, length: 0))
    let inverse = try await review(proposal, draft)
    #expect(inverse.preview(rejecting: [1]).text == "前\(first)👨‍👩‍👧‍👦\(second)结尾")
}

@Test func reviewSeparatesUpToTheFullBudgetOfSparseWordReplacements() async throws {
    let gap = String(repeating: "word ", count: 100) + "\n"
    let before = String(repeating: "old " + gap, count: DraftReview.groupLimit)
    let after = String(repeating: "new " + gap, count: DraftReview.groupLimit)
    let value = try await review(before, after)
    try #require(!value.grouped)
    #expect(value.edits.count == DraftReview.groupLimit)
    let alternate = Set(value.edits.indices.filter { $0.isMultiple(of: 2) })
    let expected = String(repeating: "old " + gap + "new " + gap, count: DraftReview.groupLimit / 2)
    #expect(value.preview(rejecting: alternate).text.utf8.elementsEqual(expected.utf8))
}

@Test func reviewFallsBackToExactAlignmentWhenTheShortSearchRunsOut() async throws {
    let before = String(repeating: "old alpha beta gamma\n", count: 200)
    let after = String(repeating: "new alpha beta gamma\n", count: 200)
    let value = try await review(before, after)
    #expect(!value.grouped && value.edits.count == 200)
    #expect(value.edits.allSatisfy { $0.original == "old" && $0.proposed == "new" })
    #expect(value.edits.last?.line == 200)
}

@Test func reviewAlignsAsciiAndUnicodePathsAndTrimsOnlySharedWhitespace() async throws {
    let ascii = (0..<128).map { String(UnicodeScalar($0)!) }.joined(separator: " ")
    let draft = "\(ascii) long_12345\r\n\told word\r\nend"
    let result = "\(ascii) long_12345\r\n\tnew word\r\nend🙂"
    let value = try await review(draft, result)
    #expect(value.edits.map(\.original) == ["old", ""])
    #expect(value.edits.map(\.proposed) == ["new", "🙂"])
    let line = ascii.filter(\.isNewline).count + 2
    #expect(value.edits.map(\.line) == [line, line + 1])
    #expect(value.preview(rejecting: [0]).text == draft + "🙂")
    let spacing = try await review("a  b\r\nc", "a b\nc")
    #expect(spacing.edits.map(\.original) == ["  ", "\r\n"])
    #expect(spacing.edits.map(\.proposed) == [" ", "\n"])
    let indent = try await review("a\r\n    b", "a\r\n  b")
    #expect(indent.edits.first?.line == 2 && indent.edits.first?.original == "    ")
}

@Test func cancelledComparisonDoesNotReopenAnOldReview() async {
    for result in ["proposal", "draft"] {
        let task = Task {
            while !Task.isCancelled { await Task.yield() }
            return try await DraftReview.compare("draft", result)
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }
}

@Test func reviewPreviewUsesExactUTF16RangesWithMixedDecisions() async throws {
    let before = "A 🧑‍💻\r\nB \u{301}C\nHello 👋"
    let after = "A 🧑🏽‍💻\nB 中文\tC\nHello 🌍"
    let review = try await review(before, after)
    #expect(review.edits.count >= 2)
    for choice in [Set<Int>(), [0], Set(review.edits.map(\.id))] {
        let preview = review.preview(rejecting: choice)
        let string = preview.text as NSString
        for edit in review.edits {
            let range = preview.ranges[edit.id]
            let expected = choice.contains(edit.id) ? edit.original : edit.proposed
            #expect(string.substring(with: range).utf8.elementsEqual(expected.utf8))
        }
    }
}

@Test func reviewKeepsAChangedLinkWholeAndDoesNotFollowIt() async throws {
    let old = "HTTPS://例子.example/a/guide?team=blue#draft"
    let new = "https://docs.example/b/plan?team=red#note"
    let value = try await review("参阅「\(old)」，时间不变。", "参阅「\(new)」，时间不变。")
    let entry = try #require(value.edits.first)
    #expect(value.edits.count == 1 && entry.details == .link)
    #expect(entry.original == old && entry.proposed == new)
    let changed = try await review("Send the file via http://a.invalid/old?item=1 anytime.",
                                   "Share the file via https://b.invalid/new?item=2 anytime.")
    #expect(changed.edits.map(\.details) == [[], [.number, .link]])
    #expect(changed.preview(rejecting: [1]).text == "Share the file via http://a.invalid/old?item=1 anytime.")
}

@Test func reviewTreatsCompoundAmountsTimesAndDatesAsUnits() async throws {
    for (old, new) in [
        ("18.25", "19.75"), ("−0.45%", "+1.35%"), ("1,200.50", "2,599.99"),
        ("1\u{202f}234,50", "4\u{202f}567,10"), ("0.1e-2", "3.8e+5"),
        ("15:45", "16:30"), ("2026-04-17", "2027-05-18"), ("12/06", "10/09"),
        ("2026年12月23", "2027年11月24"), ("１２３４", "１５３６"), ("١٢٫٣٤", "٥٦٫٧٨")
    ] {
        let pair = try await review("A \(old) Z", "A \(new) Z")
        #expect(pair.edits.map(\.original) == [Substring(old)])
        #expect(pair.edits.map(\.proposed) == [Substring(new)])
        #expect(pair.edits.map(\.details) == [.number])
    }
}

@Test func reviewIgnoresOutOfBoundsIDsFromOtherComparisons() async throws {
    let long = try await review("Send the draft by Friday.", "Share the prototype by Monday.")
    let last = try #require(long.edits.last)
    let short = try await review("A", "B")
    let empty = try await review("", "")
    let invalid: Set<Int> = [.min, -1, short.edits.count, last.id, .max]
    for id in invalid {
        #expect(short.context(for: id) == nil)
        #expect(empty.context(for: id) == nil)
    }
    #expect(short.preview(rejecting: invalid).text == "B")
    #expect(short.preview(rejecting: invalid.union([0])).text == "A")
    #expect(empty.preview(rejecting: invalid).ranges.isEmpty)
}

@Test func reviewLimitsBothDraftsByUTF8ByteCount() async throws {
    let maximum = String(repeating: "🍵", count: DraftReview.byteLimit / 4)
    let value = try await review(maximum, maximum)
    #expect(value.edits.isEmpty && value.preview().ranges.isEmpty)
    let longer = maximum + "!"
    for (input, proposal) in [(longer, ""), ("", longer)] {
        #expect(!DraftReview.supported(input, proposal))
        let skipped = try await DraftReview.compare(input, proposal)
        #expect(skipped == nil)
    }
}

@Test func reviewChecksEqualLengthSpellingsPastEmbeddedNULs() async throws {
    let prefix = String(repeating: "🍵\r\n", count: 2_000) + "\u{0}"
    let before = prefix + "e\u{301}\u{323}"
    let after = prefix + "e\u{323}\u{301}"
    #expect(before == after && before.utf8.count == after.utf8.count)
    let unchanged = try await review(before, String(decoding: before.utf8, as: UTF8.self))
    #expect(unchanged.edits.isEmpty && !unchanged.grouped)
    let changed = try await review(before, after)
    #expect(changed.edits.count == 1 && changed.edits.first?.line == 2_001)
}

@Test func reviewStopsLinksAtQuotesAndLineBreaks() async throws {
    let old = "HTTPS://old.example/guide", new = "http://new.example/manual"
    for separator in [" ", "\t", "\n", "\r\n", "\u{b}", "\u{c}", "<", ">", "\"", "`", "\u{a0}", "\u{2028}", "」"] {
        let value = try await review(old + separator + "same", new + separator + "same")
        #expect(value.edits.map(\.original) == [Substring(old)])
        #expect(value.edits.map(\.proposed) == [Substring(new)])
        #expect(value.edits.map(\.details) == [.link])
    }
}

@Test func reviewKeepsPrefixedPricesAndUnicodeNumericPartsTogether() async throws {
    for (old, new) in [
        ("USD18.25", "USD19.75"), ("EUR18,25", "EUR19,75"), ("US$18.25", "CA$19.75"),
        ("USD12,500.25", "USD13,600.40"), ("CHF1'250.40", "CHF2'380.95"),
        ("1’250.40", "2’380.95"), ("１，２５０．４０", "２，３８０．９５"),
        ("1.23e−4", "4.56e−7"), ("2026-12-24T14:30Z", "2027-11-23T15:15Z")
    ] {
        let before = "A \(old) B", after = "A \(new) B"
        let value = try await review(before, after)
        #expect(value.edits.map(\.details) == [.number])
        #expect(value.preview(rejecting: [0]).text.utf8.elementsEqual(before.utf8))
    }
}

@Test func reviewMatchesNumericSeparatorsOnlyAsWholeCharacters() async throws {
    let value = try await review("A 1️⃣.\u{301}25 Z", "A 2️⃣.\u{301}35 Z")
    #expect(value.edits.map(\.original) == ["1️⃣", "25"])
    #expect(value.preview(rejecting: [0]).text.utf8.elementsEqual("A 1️⃣.\u{301}35 Z".utf8))
    let date = try await review("2026\u{f98e}12月24", "2027\u{f98e}11月23")
    #expect(date.edits.map(\.details) == [.number])
}

@Test func reviewKeepsColumnsAndIndependentDatesSelectable() async throws {
    let value = try await review("SKU1,23,USD18.25,19.75", "SKU2,45,USD20.50,22.15")
    #expect(value.edits.map(\.original) == ["SKU1", "23", "USD18.25", "19.75"])
    #expect(value.preview(rejecting: [0, 2]).text == "SKU1,45,USD18.25,22.15")
    let dates = try await review("2026-12-24 at 14:30", "2027-11-23 at 15:15")
    #expect(dates.preview(rejecting: [1]).text == "2027-11-23 at 14:30")
    let list = try await review("１，２３４，５６７", "９，８７６，５４３")
    #expect(list.edits.map(\.original) == ["１", "２３４", "５６７"])
    let measures = try await review("5'11\"", "6'10\"")
    #expect(measures.edits.map(\.original) == ["5", "11"])
}

@Test func reviewKeepsUnicodeDomainAndPathTogetherWithoutTakingTheNextSentence() async throws {
    let old = "https://例子。测试/手册?doc=1", new = "https://网址。站点/指南?doc=2"
    let value = try await review(old + "。周五见。", new + "。周六见。")
    #expect(value.edits.map(\.details) == [[.link, .number], []])
    #expect(value.preview(rejecting: [0]).text == old + "。周六见。")
    #expect(value.preview(rejecting: [1]).text == new + "。周五见。")

    for (before, after) in [
        ("https://例子。2026/05", "https://网址。2027/06"),
        ("https://例子。第一节/草案", "https://网址。第二节/定稿"),
        ("https://例子.测试。周五/上午", "https://网址.站点。周六/下午"),
        ("https://例子.测试/文档。明天见", "https://网址.站点/说明。后天见")
    ] {
        let pair = try await review(before, after)
        let entry = try #require(pair.edits.first)
        #expect(entry.original == before.prefix { $0 != "。" })
        #expect(entry.details == .link)
        #expect(pair.edits.dropFirst().allSatisfy { !$0.details.contains(.link) })
    }
}

@Test func reviewKeepsWholeUnicodePathsAndSeveralHostLabels() async throws {
    for (old, new) in [
        ("https://例子。测试。无效/手册?doc=1", "https://网址。站点。无效/指南?doc=2"),
        ("https://a.invalid/目录（旧）/v1", "https://b.invalid/章节（新）/v2"),
        ("HTTPS://例子。测试/报告（甲）/附录（草稿）/1", "http://网址。站点/清单（乙）/图表（复核）/2")
    ] {
        let value = try await review(old + "。周五见。", new + "。周六见。")
        #expect(value.edits.map(\.details) == [[.link, .number], []])
        #expect(value.preview(rejecting: [0]).text == old + "。周六见。")
        #expect(value.preview(rejecting: [1]).text == new + "。周五见。")
    }
}

@Test func reviewLeavesParentheticalProseOutOfLinks() async throws {
    for (old, new, suffix) in [
        ("https://a.invalid", "https://b.invalid", "（说明）/备注"),
        ("https://a.invalid/说明", "https://b.invalid/介绍", "（草稿）"),
        ("https://a.invalid/说明", "https://b.invalid/介绍", "（旧版）/ 备注"),
        ("https://a.invalid/说明", "https://b.invalid/介绍", "（未闭合/附录"),
        ("https://例子", "https://网址", "。记录。2026/11"),
        ("https://例子", "https://网址", "。记录。第二节/草稿")
    ] {
        let value = try await review(old + suffix, new + suffix)
        #expect(value.edits.map(\.original) == [Substring(old)])
        #expect(value.edits.map(\.proposed) == [Substring(new)])
        #expect(value.edits.map(\.details) == [.link])
    }
}
