import Foundation
@testable import OneclickReview
import Testing

@Test func linkScanningUsesWholeCharactersAtBothBoundaries() throws {
    let first = "https://z.test/", second = "https://y.test/b"
    // U+0600 prepends the following scalar. The space is not an
    // independent whitespace character and does not start a new word.
    let attached = "\u{600} \(second)"
    #expect(ReviewDetails.linkInPhrase(attached[...]) == nil)
    let phrase = "\t\(first)\u{202f}\(attached)\n"
    let link = try #require(ReviewDetails.linkInPhrase(phrase[...]))
    #expect(link.utf8.elementsEqual(first.utf8))
    #expect(NSRange(link.startIndex..<link.endIndex, in: phrase) == NSRange(location: 1, length: first.utf16.count))
    let two = "See \(first)\u{a0}\(second)"
    #expect(ReviewDetails.linkInPhrase(two[...]) == nil)
    #expect(ReviewDetails.linkInPhrase(first[...]) == nil)
}

@Test func standaloneLinksRetainTheirBytesAndOffsets() throws {
    let prefix = "👩🏽‍💻 Étude "
    for gap in ["\t", "\r\n", "\u{85}", "\u{1680}", "\u{2003}", "\u{202f}", "\u{3000}"] {
        let url = "hTTps://files.invalid/résume\u{301}/👋🏾/e\u{301}"
        let text = prefix + gap + url + gap + "说明"
        let link = try #require(ReviewDetails.linkInPhrase(text[...]))
        #expect(link.utf8.elementsEqual(url.utf8))
        let range = NSRange(link.startIndex..<link.endIndex, in: text)
        #expect(range == NSRange(location: prefix.utf16.count + gap.utf16.count, length: url.utf16.count))
        #expect(ReviewDetails.inChange(link) == .link)
    }
}

@Test func aLongASCIIAddressCanContainManyFalseSchemeStarts() throws {
    let url = "HTTPS://files.invalid/" + String(repeating: "hthx-", count: 24_000) + "v3"
    let text = "Read " + url + " now"
    let link = try #require(ReviewDetails.linkInPhrase(text[...]))
    #expect(link.utf8.elementsEqual(url.utf8))
    #expect(ReviewDetails.inChange(link) == [.number, .link])
    #expect(text.distance(from: text.startIndex, to: link.startIndex) == 5)
    #expect(text[link.endIndex...] == " now")
}

@Test func unicodeHostsAndPathsPreserveWholeCharactersBetweenASCIIRuns() throws {
    let path = String(repeating: "notes/", count: 128)
    for middle in ["讲义", "e\u{301}", "😀", "a\"\u{301}b", "a\u{600} b"] {
        let link = "hTTps://例子.test/" + path + middle + "/" + path + "预览"
        for stop in [" ", "\t", "\r\n", ">", "\"", "\u{202f}", "。", "，", "（见备注）"] {
            let text = "See " + link + stop + "说明"
            let part = text.dropFirst(4)
            let end = try #require(ReviewDetails.linkEnd(part))
            #expect(part[..<end].utf8.elementsEqual(link.utf8))
            #expect(part[end...] == Substring(stop + "说明"))
        }
    }
}

@Test func linkFlagsUseTheSameASCIISchemeAsTheTokenizer() {
    // Only ASCII letters are valid in the scheme. Long s (U+017F) can
    // fold to s in a Unicode search. Combining marks in the path are data.
    for stem in ["", "请看 ", "👩🏾‍💻 ", String(repeating: "a", count: 128)] {
        for scheme in ["http://", "hTtPs://", "HTTP://"] {
            let linked = stem + scheme + "\u{301}example.test"
            #expect(ReviewDetails.inChange(linked[...]) == .link)
        }
        for scheme in ["httpſ://", "hＴtps://", "https:/", "foo://", "h\u{301}ttp://", "https:／／"] {
            let label = stem + scheme + "example.test"
            #expect(ReviewDetails.inChange(label[...]).isEmpty)
        }
    }
    for code in ["０", "7", "٧"] {
        let mixed = "备忘 🧑🏽‍💻 " + code + " -> HTTPS://文档.test"
        #expect(ReviewDetails.inChange(mixed[...]) == [.number, .link])
    }
    for size in 0...12 {
        for text in ["", ":", "//", "://", "x://", "s://", "htt://", "ttps://x", "http:", "https:/"] {
            let value = String(repeating: " ", count: size) + text
            #expect(!ReviewDetails.inChange(value[...]).contains(.link))
        }
    }
}

@Test func numberFlagsMatchDecimalScalarsAcrossByteBoundaries() {
    for padding in 0...15 {
        let prefix = String(repeating: ".", count: padding)
        for token in ["0", "9", "７", "٠", "°", "±", "÷", "☀️", "😄", " ", "一", "𝟛", "²", "/", ":"] {
            let body = prefix + token + " https://文档.test/°"
            let digit = token.unicodeScalars.contains { $0.properties.numericType == .decimal }
            let middle = prefix + token + String(repeating: "x", count: 32)
            for value in [prefix + token, middle, body, body + prefix + token] {
                let boxed = "7" + value + "8"
                let part = boxed.dropFirst().dropLast()
                #expect(ReviewDetails.inChange(part).contains(.number) == digit)
            }
        }
        let allASCII = (0...127).map { String(UnicodeScalar($0)!) }
        let mismatches = allASCII.filter { byte in
            let text = prefix + byte + String(repeating: ".", count: 16)
            return ReviewDetails.inChange(text[...]).contains(.number) != ("0"..."9").contains(byte)
        }
        #expect(mismatches.isEmpty)
    }
}

@Test func scaleHintsMatchExactScalarsWithinTheChange() {
    for edge in ["", "ab", String(repeating: "x", count: 512)] {
        for mark in ["", "%", "％", "‰", "‱", "—", "Ｚ", "﹪", "…％", "‰\u{301}"] {
            // Keep both real marks and lookalikes outside the active slice.
            let text = "（％" + edge + mark + edge + "%‰"
            let part = text.dropFirst(2).dropLast(2)
            let expected = part.unicodeScalars.contains(where: ReviewDetails.scaleScalar)
            #expect(ReviewDetails.containsScaleMark(part) == expected)
        }
    }
}
