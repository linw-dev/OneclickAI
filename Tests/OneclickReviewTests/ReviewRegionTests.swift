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
