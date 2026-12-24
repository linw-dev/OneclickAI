import Testing
@testable import OneclickCore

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
