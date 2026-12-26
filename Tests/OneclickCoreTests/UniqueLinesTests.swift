import Testing
@testable import OneclickCore

@Test func repeatedBlocksKeepNewRowsEmptyLinesAndFirstSpellings() throws {
    let breaks = ["\n", "\r\n", "\r", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}"]
    for gap in breaks {
        let unit = ["第一行", "Cafe\u{301}", "👩🏽‍💻", "Café", "A", ""].joined(separator: gap)
        let batch = String(repeating: unit, count: 40)
        let expected = "第一行\nCafe\u{301}\n👩🏽‍💻\nA"
        for (input, wanted) in [
            (batch, expected + "\n"),
            (batch + "Last", expected + "\nLast"),
            ("Top\n\n" + batch + "New\n" + batch + "End", "Top\n\n" + expected + "\nNew\nEnd"),
            (batch + "AB\nA\nCafé\n", expected + "\nAB\n")
        ] {
            #expect(try TextTool.uniqueLines.apply(to: input).utf8.elementsEqual(wanted.utf8))
            #expect(try TextLines.unique(input) { _ in .max }.utf8.elementsEqual(wanted.utf8))
        }
    }
}

@Test func matchingPrefixesMustEndAtACompleteLineBreak() throws {
    for count in [62, 63, 64, 65, 127, 128, 16_383, 16_384, 16_447, 16_448, 32_831] {
        let row = String(repeating: "x", count: count)
        for gap in ["\r\n", "\u{85}", "\u{2028}"] {
            let head = "same\n" + row
            let input = head + gap + "A\n" + head + gap + "B\n" + head + "!"
            let wanted = "same\n" + row + "\nA\nB\n" + row + "!"
            #expect(try TextTool.uniqueLines.apply(to: input).utf8.elementsEqual(wanted.utf8))
        }
        let a = "seed\n" + row + "\r\nleft\nseed\n" + row + "\rright\n"
        #expect(try TextTool.uniqueLines.apply(to: a) == "seed\n" + row + "\nleft\nright\n")
    }
}

@Test func repeatedHeadersKeepLongRowsWhoseTailsDiffer() throws {
    for length in [64, 128, 2_048, 16_384] {
        let common = String(repeating: "x", count: length)
        let rows = (100...111).map { common + String($0) }
        for gap in ["\n", "\r\n", "\u{2028}"] {
            let source = rows.map { "Seed" + gap + $0 }.joined(separator: gap)
            let expected = (["Seed"] + rows).joined(separator: "\n")
            #expect(try TextTool.uniqueLines.apply(to: source).utf8.elementsEqual(expected.utf8))
        }
    }
}

@Test func matchingPeriodsNeverResumeInsideCRLF() throws {
    for count in [63, 127, 511, 16_383] {
        let row = String(repeating: "z", count: count)
        let source = String(repeating: row + "\r", count: 5) + "\nlast\n" + row
        #expect(try TextTool.uniqueLines.apply(to: source) == row + "\nlast")
    }
}

@Test func duplicateRunsAvoidRehashingEveryMatchingLine() throws {
    let rows = (100...199).map { "\($0)\n" }.joined()
    let input = String(repeating: rows, count: 100)
    var visits = 0
    let output = try TextLines.unique(input) {
        visits += 1
        return UInt32($0) ?? .max
    }
    #expect(output == rows)
    #expect(visits < 5_000)
}

@Test func cancellingDuringARepeatedRunStopsTheScan() async {
    let action = Task {
        var visits = 0
        return try TextLines.unique(String(repeating: "abc\n", count: 90_000)) { _ in
            visits += 1
            if visits == 2 { withUnsafeCurrentTask { $0?.cancel() } }
            return 0
        }
    }
    await #expect(throws: CancellationError.self) { _ = try await action.value }
}

@Test func uniqueLinesKeepsTheFirstSpellingAcrossDifferentByteLengths() throws {
    var input = ""
    var expected = ""
    for index in 1_000_000..<1_002_000 {
        let prefix = "prefix\(index)"
        let short = prefix + "é"
        let long = prefix + "e\u{301}"
        let (first, duplicate) = index.isMultiple(of: 2) ? (short, long) : (long, short)
        input += first + "\r\n" + duplicate + "\u{2028}"
        expected += first + "\n"
    }
    #expect(try TextTool.uniqueLines.apply(to: input).utf8.elementsEqual(expected.utf8))
}

@Test func uniqueLinesChecksWholeLinesEvenWhenAllHashesCollide() throws {
    let samples = [
        ("prefix-long\nprefix\nprefix-long\nprefix\n", "prefix-long\nprefix\n"),
        ("\nA\nA\n\nB\nB", "\nA\nB"),
        ("é\r\ne\u{301}\u{85}e\nÉ\ré\nE\u{301}", "é\ne\nÉ"),
        ("ab\u{2029}ab\u{2028}abc\nab\nABC\nabc", "ab\nabc\nABC"),
        ("K\nK\nk\nK\nK", "K\nk"),
    ]
    for (input, expected) in samples {
        for key in [UInt32.zero, UInt32.max] {
            let output = try TextLines.unique(input) { _ in key }
            #expect(output.utf8.elementsEqual(expected.utf8))
        }
    }
}

@Test func uniqueLinesRecoversALongOriginalAcrossScanBoundaries() throws {
    let prefix = String(repeating: "x", count: 32_767)
    let first = prefix + "e\u{301}"
    let input = first + "\r\n" + prefix + "é\n" + prefix + "\n" + first
    let output = try TextLines.unique(input) { _ in 1 }
    #expect(output.utf8.elementsEqual((first + "\n" + prefix).utf8))
}
