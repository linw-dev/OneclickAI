import Foundation
import OneclickCore
import Testing

@Test func lineScansRespectBreaksAndSpacesAtEveryByteAlignment() throws {
    let breaks = ["\n", "\r", "\r\n", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}"]
    let spaces = [" ", "\t", "\u{a0}", "\u{1680}", "\u{2000}", "\u{200a}", "\u{202f}", "\u{205f}", "\u{3000}"]
    for offset in 0..<8 {
        let head = String(repeating: "a", count: 16 + offset)
        let tail = "second line 🌍"
        for separator in breaks {
            let input = head + separator + head + separator + tail
            let expected = head + "\n" + head + "\n" + tail
            #expect(try TextTool.cleanSpacing.apply(to: input).utf8.elementsEqual(expected.utf8))
            #expect(try TextTool.uniqueLines.apply(to: input) == head + "\n" + tail)
            #expect(try TextTool.joinLines.apply(to: input) == head + " " + head + " " + tail)
        }
        for space in spaces {
            let input = head + space + "  \t" + space + tail
            let expected = head + " " + tail
            #expect(try TextTool.cleanSpacing.apply(to: input).utf8.elementsEqual(expected.utf8))
        }
    }
}

@Test func spacingKeepsThePrefixAndResumesAtTheFirstChangedRun() throws {
    for length in [0, 1, 7, 8, 9, 15, 16, 16_383, 16_384, 16_385] {
        let prefix = String(repeating: "x", count: length) + "中文。\n"
        let clean = prefix + "A B\nहिन्दी\n"
        let dirty = prefix + "\t A \t    B \r\nहिन्दी\n"
        for text in [clean, dirty, NSString(string: dirty) as String] {
            #expect(try TextTool.cleanSpacing.apply(to: text).utf8.elementsEqual(clean.utf8))
        }
        let longRun = prefix + String(repeating: "\t ", count: length) + "last\t"
        #expect(try TextTool.cleanSpacing.apply(to: longRun) == prefix + "last")
    }
}

@Test func collapsingASpaceStillRespectsPrependAndAttachedMarks() throws {
    let head = "abcde\u{301}f  👩🏽‍💻\n"
    let expected = "abcde\u{301}f 👩🏽‍💻\n"
    for mark in ["\u{301}", "\u{200c}", "\u{200d}", "\u{20e3}", "\u{fe0f}", "\u{1f3fb}", "\u{1f3ff}"] {
        let source = head + "A\t   " + mark + " B"
        let actual = try TextTool.cleanSpacing.apply(to: source)
        #expect(actual.utf8.elementsEqual((expected + "A B").utf8))
    }
    let attached = "\u{605}\u{a0}B"
    #expect(try TextTool.cleanSpacing.apply(to: head + attached).utf8.elementsEqual((expected + attached).utf8))
}

@Test func punctuationAndNonbreakControlBytesSurviveCleaningAndDeduplication() throws {
    let row = "A\0\u{1f}!¢··… हिन्दी 中。 e\u{301} 🍵"
    let input = row + "\r\n" + row + "\n" + "  " + row + "\t\n"
    let result = try TextPipeline([.cleanSpacing, .uniqueLines]).apply(to: input)
    #expect(result.utf8.elementsEqual((row + "\n").utf8))
}
