import Foundation
import Testing
@testable import OneclickAI

private let replyMarker = "\u{feff}"

@Test(arguments: [true, false])
func markerAtAReplyBoundarySurvivesSingleByteReads(stream: Bool) async throws {
    let parts = #"{"choices":[{"index":1,"text":"other"},{"index":0,"message":{"content":[{"text":"\uFEff甲"},{"content":"\uFeFfe\u0301"},{"text":null,"content":"ignore"}]},"finish_reason":"stop"}]}"#
    let body = stream ? "data: \(parts)\r\n\r\ndata: [DONE]\r\n" : parts
    let mock = MockTransport([.init(200, body, chunkSize: 1)])
    let client = OpenAICompatibleService(config: mock.provider(stream: stream), session: mock.session)
    let result = try await client.streamTransform(text: "sample", agent: AIAgent.defaults[0]) { _ in }
    let expected = replyMarker + "甲" + replyMarker + "e\u{301}"
    #expect(result.text.utf8.elementsEqual(expected.utf8))
    #expect(result.rawText.utf8.elementsEqual(expected.utf8))
    #expect(mock.calls.count == 1)
}

@Test func markerOnlyDeltasSurviveWithoutDelayingVisibleText() throws {
    for count in 1...3 {
        var stream = CompletionStream(structured: false)
        let invisible = String(repeating: replyMarker, count: count)
        #expect(try stream.receive(sse(invisible), elapsed: .zero) == .skip)
        let first = invisible + "A"
        #expect(try stream.receive(sse("A"), elapsed: .milliseconds(1)) == .preview(first))
        #expect(try stream.receive(sse(invisible), elapsed: .milliseconds(34)) == .skip)
        let next = first + invisible + replyMarker + replyMarker + "中"
        let chunk = replyMarker + replyMarker + "中"
        #expect(try stream.receive(sse(chunk), elapsed: .milliseconds(35)) == .preview(next))
        _ = try stream.receive(sse("🌱" + replyMarker), elapsed: .milliseconds(36))
        _ = try stream.receive("data: [DONE]")
        let expected = next + "🌱" + replyMarker
        #expect(try stream.finish().text.utf8.elementsEqual(expected.utf8))
    }
}

@Test(arguments: [false, true])
func blankPrefixesNeverBecomeManualWriteTargets(structured: Bool) throws {
    let prefix = " \u{200b}\t\u{feff}\r\n"
    let opening = structured ? #"{"transformed_text":" \u200B\t\uFEFF\r\n"# : prefix
    var stream = CompletionStream(structured: structured)
    #expect(try stream.receive(sse(opening), elapsed: .zero) == .skip)
    #expect(try stream.receive(sse(" "), elapsed: .milliseconds(1)) == .skip)

    var empty = stream
    if structured { #expect(try empty.receive(sse(#""}"#)) == .skip) }
    #expect(try empty.receive("data: [DONE]") == .done)
    #expect(throws: AIServiceError.self) { try empty.finish() }

    let visible = prefix + " 中"
    #expect(try stream.receive(sse("中"), elapsed: .milliseconds(2)) == .preview(visible))
    #expect(try stream.receive(sse("!"), elapsed: .milliseconds(3)) == .skip)
    #expect(try stream.receive(sse(" "), elapsed: .milliseconds(35)) == .preview(visible + "! "))
    if structured { _ = try stream.receive(sse(#""}"#), elapsed: .milliseconds(36)) }
    _ = try stream.receive("data: [DONE]")
    #expect(try stream.finish().text.utf8.elementsEqual((visible + "! ").utf8))
}

@Test func splitBlankEscapesKeepTheFirstVisibleFrameAvailable() throws {
    var stream = CompletionStream(structured: true)
    #expect(try stream.receive(sse(#"{"transformed_text":"\u20"#), elapsed: .zero) == .skip)
    #expect(try stream.receive(sse(#"0B\uF"#), elapsed: .milliseconds(1)) == .skip)
    #expect(try stream.receive(sse(#"EFF "#), elapsed: .milliseconds(2)) == .skip)
    let expected = "\u{200b}\u{feff} 🌊"
    #expect(try stream.receive(sse(#"\uD83C\uDF0A"}"#), elapsed: .milliseconds(3)) == .preview(expected))
    _ = try stream.receive("data: [DONE]")
    #expect(try stream.finish().text.utf8.elementsEqual(expected.utf8))
}

@Test func structuredMarkersDoNotUseTheNextFrameOrLoseEscapeProgress() throws {
    let opening = #"{"transformed_text":"\uFEFF"#
    var visible = CompletionStream(structured: true)
    #expect(try visible.receive(sse(opening), elapsed: .zero) == .skip)
    #expect(try visible.receive(sse("A"), elapsed: .milliseconds(1)) == .preview(replyMarker + "A"))

    var escaped = CompletionStream(structured: true)
    #expect(try escaped.receive(sse(opening + "\\"), elapsed: .zero) == .skip)
    let expected = replyMarker + "\nX"
    #expect(try escaped.receive(sse("nX\\"), elapsed: .milliseconds(1)) == .preview(expected))
    _ = try escaped.receive(sse(#"t"}"#), elapsed: .milliseconds(2))
    _ = try escaped.receive("data: [DONE]")
    #expect(try escaped.finish().text.utf8.elementsEqual((expected + "\t").utf8))
}

@Test func structuredMarkerSurvivesEveryScalarSplitAndFinalValidation() throws {
    let source = #"{"nested":{"transformed_text":"ignore"},"\u0074ransformed_text":"\uFEFF"# +
        replyMarker + #"e\u0301\uD83C\uDF31"}"#
    let expected = replyMarker + replyMarker + "e\u{301}🌱"
    let units = Array(source.unicodeScalars)
    for i in 0...units.count {
        var stream = CompletionStream(structured: true)
        for piece in [units[..<i], units[i...]] {
            let chunk = String(String.UnicodeScalarView(piece))
            if case .preview(let preview) = try stream.receive(sse(chunk), elapsed: .milliseconds(piece.startIndex * 40)) {
                #expect(expected.utf8.starts(with: preview.utf8))
            }
        }
        _ = try stream.receive("data: [DONE]")
        let result = try stream.finish()
        #expect(result.raw.utf8.elementsEqual(source.utf8))
        try #require(result.text.utf8.elementsEqual(expected.utf8))
    }
}

@Test func restoringAReplyMarkerCannotRepairAnInvalidEnvelopeOrAuthorizeAnEmptyWrite() throws {
    // A platform that always kept the marker already treats malformed plain
    // Markdown as a literal reply. Only a recovered marker requires the extra guard.
    let probe = try JSONSerialization.jsonObject(with: Data(#"{"x":"\uFEFF"}"#.utf8)) as? [String: String]
    for structured in [true, false] where structured || probe?["x"] == "" {
        for pieces in [[#"{"transformed_text":"#, replyMarker + #""A"}"#],
                       [#"{"transformed_text":"#, replyMarker + #"""}"#]] {
            var stream = CompletionStream(structured: structured)
            for piece in pieces { _ = try stream.receive(sse(piece)) }
            _ = try stream.receive("data: [DONE]")
            #expect(throws: AIServiceError.self) { try stream.finish() }
        }
    }
    for value in [replyMarker, replyMarker + "\n " + replyMarker] {
        #expect(throws: AIServiceError.self) { try CompletionDecoder.finalize(value) }
        let document = #"{"transformed_text":""# + value.replacingOccurrences(of: "\n", with: "\\n") + #""}"#
        #expect(throws: AIServiceError.self) { try CompletionDecoder.finalize(document, structured: true) }
    }
}

@Test func markerRestorationCannotChangeMetadataOrIgnoreBrokenFields() throws {
    for object in [
        #"{"error":true,"content":"\uFEFFignored"}"#,
        #"{"choices":[{"message":{"refusal":"no","content":"\uFEFFignored"}}]}"#,
        #"{"choices":[{"text":"\uFEFFignored","finish_reason":"length"}]}"#,
        #"{"content":"\uFEFFignored","other":"\ud800"}"#,
        #"{"other":"\q","content":"\uFEFFignored"}"#,
    ] {
        var stream = CompletionStream(structured: false)
        #expect(throws: AIServiceError.self) { try stream.receive("data: " + object) }
    }
    var plain = CompletionStream(structured: false)
    _ = try plain.receive(#"{"other":"\uFeFFnote","content":"!\uFEFFe\u0301\\uFEFF"}"#)
    let expected = "!" + replyMarker + "e\u{301}\\uFEFF"
    #expect(try plain.finish().text.utf8.elementsEqual(expected.utf8))
}

@Test func literalAndEscapedResponsePrefixesCanShareTheSameDocument() throws {
    let document = #"""
    {"content":[{"text":"\u0021\uFEFFa"},{"text":"!!b"},{"content":"\uFeFF!\uFEFFc"},
                {"text":"\uFEFF\uFEFFd"},{"text":"!e\u0301🌱"}],"other":"\uFEFF","":"\uFEFF"}
    """#
    let mark = replyMarker
    let parts = ["!" + mark + "a", "!!b", mark + "!" + mark + "c", mark + mark + "d", "!e\u{301}🌱"]
    let expected = parts.joined()
    let parsed = try CompletionDecoder.complete(in: Data(document.utf8), structured: false)
    #expect(parsed.text.utf8.elementsEqual(expected.utf8))
    #expect(parsed.raw.utf8.elementsEqual(expected.utf8))

    var stream = CompletionStream(structured: false)
    for part in parts { _ = try stream.receive(sse(part)) }
    _ = try stream.receive("data: [DONE]")
    #expect(try stream.finish().text.utf8.elementsEqual(expected.utf8))
}

@Test func markerProtectionKeepsControlFieldsConsistentWithFoundation() throws {
    let probe = Data(#"{"x":"\uFEFFstop"}"#.utf8)
    let fields = try #require(try JSONSerialization.jsonObject(with: probe) as? [String: String])
    let stop = Data(#"{"choices":[{"finish_reason":"\uFEFFstop","message":{"refusal":"\uFEFF","content":"\uFEFFx"}}]}"#.utf8)
    let chunk = Data(#"{"object":"\uFEFFchat.completion.chunk","choices":[{"text":"\uFEFFx"}]}"#.utf8)
    if fields["x"] == "stop" {
        let event = try CompletionDecoder.decode(stop)
        #expect(event.finished)
        #expect(event.content?.value == replyMarker + "x")
        #expect(throws: AIServiceError.self) { try CompletionDecoder.decode(chunk, standalone: true) }
    } else {
        #expect(throws: AIServiceError.self) { try CompletionDecoder.decode(stop) }
        let result = try CompletionDecoder.decode(chunk, standalone: true)
        #expect(!result.finished)
        #expect(result.content?.value == replyMarker + "x")
    }
}

@Test func removingRestoredEnvelopePrefixKeepsLaterMarkers() throws {
    // Only a marker that Foundation would drop can be an envelope prefix.
    let probe = Data(#"{"x":"\uFEFFx"}"#.utf8)
    let fields = try #require(try JSONSerialization.jsonObject(with: probe) as? [String: String])
    let prefix = (fields["x"] == "x" ? replyMarker : "") + #"{"transformed_text":"#
    func finish(_ a: String, _ b: String) throws -> (text: String, raw: String) {
        var stream = CompletionStream(structured: true)
        _ = try stream.receive(sse(a))
        _ = try stream.receive(sse(b))
        _ = try stream.receive("data: [DONE]")
        return try stream.finish()
    }

    let first = prefix + #""A"#
    let second = replyMarker + #"B"}"#
    let result = try finish(first, second)
    #expect(result.text.utf8.elementsEqual(("A" + replyMarker + "B").utf8))
    #expect(result.raw.utf8.elementsEqual((first + second).utf8))
    #expect(throws: AIServiceError.self) { try finish(prefix, replyMarker + #""A"}"#) }
}

@Test func ordinaryEscapesAndAnEmptyKeyCannotHideALaterMarker() throws {
    for count in [0, 1, 3, 4, 5, 64] {
        let letters = String(repeating: "u", count: count)
        let document = #"{"noise":"\n\#(letters)","a":"\uFEFF","":"\uFEFF","content":"\uFeFFx"}"#
        let result = try CompletionDecoder.complete(in: Data(document.utf8), structured: false)
        let expected = replyMarker + "x"
        #expect(result.text.utf8.elementsEqual(expected.utf8))
        #expect(result.raw.utf8.elementsEqual(expected.utf8))
    }
}
