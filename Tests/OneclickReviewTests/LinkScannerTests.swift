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
