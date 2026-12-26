import Foundation
import Testing
@testable import OneclickAI

@Test func nativeAndFoundationBackedEnvelopesKeepTheSameBytes() throws {
    let expected = "  甲 · e\u{301} é 🌱 👩🏽‍💻\r\n\t\"quoted\" \u{0000}  "
    let content = try JSONEncoder().encode(expected)
    let document = #"{"transformed_text":"# + String(decoding: content, as: UTF8.self) + "}"
    let fence = String(repeating: "\u{60}", count: 3)
    for separator in ["", "\r", "\n", "\r\n", "\u{2028}"] {
        let text = separator.isEmpty ? document : fence + "JSON" + separator + document + "\n" + fence
        let raw = "  " + text + "\n"
        let data = try JSONSerialization.data(withJSONObject: ["content": raw])
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: String])
        let bridged = try #require(root["content"])
        for reply in [raw, bridged] {
            let result = try CompletionDecoder.finalize(reply, structured: true)
            #expect(result.text.utf8.elementsEqual(expected.utf8))
            #expect(result.raw.utf8.elementsEqual(raw.utf8))
        }
    }
}
