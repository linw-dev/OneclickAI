import Foundation
import Testing
@testable import OneclickAI

@Test func byteComparisonsMatchUTF8SequencesIncludingEmbeddedNulls() {
    let bridged = NSString(string: "Cafe\u{301}\n \u{0}👩🏼‍💻") as String
    let samples = ["", "a", "A", "ab", "é", "e", "e\u{301}", "👩", "👩🏼‍💻", "\u{0}", "a\u{0}z", "a\u{0}b",
                   "Cafe\u{301}", "Café", "Cafe\u{301}\n \u{0}👩🏼‍💻", bridged, String(repeating: "任意 🍵", count: 4_000)]
    for text in samples {
        for prefix in samples {
            #expect(WorkbenchText.equal(text, prefix) == text.utf8.elementsEqual(prefix.utf8))
            #expect(WorkbenchText.hasPrefix(text, prefix: prefix) == text.utf8.starts(with: prefix.utf8))
        }
    }
}

@Test func workbenchCountsUnicodeLinesWithoutBreakingCRLFPairs() {
    let factors = ["", "\r", "\n", "\r\n", "\n\r", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}",
                   "\t", "👩🏽‍💻", "\u{0605}", "\u{301}", "cat", "中文"]
    for left in factors {
        for right in factors {
            let text = left + right + "\n"
            let expected = text.reduce(into: 1) { if $1.isNewline { $0 += 1 } }
            #expect(WorkbenchText.lineCount(text) == expected)
        }
    }
}
