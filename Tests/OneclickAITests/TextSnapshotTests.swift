import Foundation
import Testing
@testable import OneclickAI

@Test func byteComparisonsMatchUTF8SequencesIncludingEmbeddedNulls() {
    let bridged = NSString(string: "Cafe\u{301}\n \u{0}👩🏼‍💻") as String
    let samples = ["", "a", "A", "ab", "é", "e", "e\u{301}", "👩", "👩🏼‍💻", "\u{0}", "a\u{0}z", "a\u{0}b",
                   "Cafe\u{301}", "Café", "Cafe\u{301}\n \u{0}👩🏼‍💻", bridged, String(repeating: "任意 🍵", count: 4_000)]
    for text in samples {
        for prefix in samples {
            #expect(TextSnapshot.equal(text, prefix) == text.utf8.elementsEqual(prefix.utf8))
            #expect(TextSnapshot.hasPrefix(text, prefix: prefix) == text.utf8.starts(with: prefix.utf8))
        }
    }
}
