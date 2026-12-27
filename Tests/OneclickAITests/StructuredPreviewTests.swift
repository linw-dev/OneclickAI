import Foundation
import Testing
@testable import OneclickAI

@Test func previewDecodesEveryEscapeAtEveryBoundary() throws {
    let source = #"{"transformed_text":"A\"\\\/\b\f\n\r\t\u0000\u03a9\uD83c\udf31e\u0301中文🌊"}"#
    let expected = try CompletionDecoder.finalize(source, structured: true).text
    let scalars = Array(source.unicodeScalars)
    for split in 0...scalars.count {
        var preview = StructuredPreview()
        preview.append(String(String.UnicodeScalarView(scalars[..<split])))
        let first = preview.snapshot()
        if let first { #expect(expected.utf8.starts(with: first.utf8)) }
        preview.append(String(String.UnicodeScalarView(scalars[split...])))
        let result = try #require(preview.snapshot() ?? first)
        #expect(expected.utf8.elementsEqual(result.utf8))
        #expect(preview.snapshot() == nil)
    }
}

@Test func previewIgnoresMetadataStringsAndNestedFields() throws {
    let fence = String(repeating: "\u{60}", count: 3)
    let nested = #"{"meta":[{"transformed_text":"nested, \"wrong\" [ ]"}],"text":"quote \"transformed_text\":","ok":true,"#
    let source = "\(fence)json\n" + nested + #""\u0074ransformed_text":"正确\n🌱","tail":"ignored"}"# + "\n" + fence
    let answer = "正确\n🌱"
    var stream = CompletionStream(structured: true)
    var snapshots = [String]()
    for (index, scalar) in source.unicodeScalars.enumerated() {
        let event = try stream.receive(sse(String(scalar)), elapsed: .milliseconds(index * 40))
        if case .preview(let current) = event { snapshots.append(current) }
    }
    #expect(snapshots == ["正", "正确", "正确\n", answer])
    _ = try stream.receive("data: [DONE]")
    #expect(try stream.finish().text == answer)
}

@Test func previewDoesNotExposeUntrustedEnvelopesOrIncompleteEscapes() throws {
    for raw in [#"{"other":{"transformed_text":"nested"}}"#,
                #"not JSON {"transformed_text":"text"}"#,
                #"{"transformed_text":"never\uDE80"}"#,
                #"{"transformed_text":"never\uD83D\u0002"}"#,
                #"{"transformed_text":"never\uD83D"#,
                #"{"transformed_text":"never\q"}"#,
                #"{"transformed_text":false}"#] {
        var stream = CompletionStream(structured: true)
        #expect(try stream.receive(sse(raw), elapsed: .zero) == .skip)
        _ = try stream.receive("data: [DONE]")
        #expect(throws: AIServiceError.self) { try stream.finish() }
    }
}

@Test func skippedFramesStillAdvanceTheStructuredDecoder() throws {
    var stream = CompletionStream(structured: true)
    let chunks = [#"{"transformed_text":"one"#, " two", " three\\", "uD83D", "\\uD", "E80", #""}"#]
    var frames = [String]()
    for (index, chunk) in chunks.enumerated() {
        if case .preview(let value) = try stream.receive(sse(chunk), elapsed: .milliseconds(index * 10)) {
            frames.append(value)
        }
    }
    _ = try stream.receive("data: [DONE]")
    // The partial surrogate at 40 ms cannot consume the next visible frame.
    #expect(frames == ["one", "one two three🚀"])
    #expect(try stream.finish().text == "one two three🚀")
}

@Test func structuredStreamKeepsExactLongOutput() throws {
    var stream = CompletionStream(structured: true)
    let fragment = "  设计稿 · \"v2\"\n🌊 e\u{301}"
    let literal = String(decoding: try JSONEncoder().encode(fragment), as: UTF8.self)
    let payload = try sse(String(literal.dropFirst().dropLast()))
    _ = try stream.receive(sse(#"{"transformed_text":""#), elapsed: .zero)
    var last = ""
    for index in 1...2_048 {
        if case .preview(let current) = try stream.receive(payload, elapsed: .milliseconds(index * 40)) {
            last = current
        }
    }
    let expected = String(repeating: fragment, count: 2_048)
    #expect(last.utf8.elementsEqual(expected.utf8))
    _ = try stream.receive(sse(#""}"#), elapsed: .seconds(100))
    _ = try stream.receive("data: [DONE]")
    let output = try stream.finish().text
    #expect(output.utf8.elementsEqual(expected.utf8))
}

@Test func invisibleFragmentsDoNotDelayStructuredPreviews() throws {
    var stream = CompletionStream(structured: true)
    #expect(try stream.receive(sse(#"{"transformed_text":""#), elapsed: .zero) == .skip)
    #expect(try stream.receive(sse("你"), elapsed: .milliseconds(1)) == .preview("你"))
    #expect(try stream.receive(sse("好"), elapsed: .milliseconds(2)) == .skip)
    #expect(try stream.receive(sse(#"\uD83C"#), elapsed: .milliseconds(34)) == .skip)
    #expect(try stream.receive(sse(#"\uDF31"#), elapsed: .milliseconds(35)) == .preview("你好🌱"))
    #expect(try stream.receive(sse(#"!"}"#), elapsed: .milliseconds(36)) == .skip)
    _ = try stream.receive("data: [DONE]")
    #expect(try stream.finish().text == "你好🌱!")
}

@Test func structuredPreviewsAdvanceWhenEveryChunkEndsInsideAnEscape() throws {
    let escapes = [#"\u4E2D"#, #"\u6587"#, #"\u3002"#, #"\uD83C"#, #"\uDF31"#, #"\u7EC8"#]
    let expected: [String?] = [nil, "中文", "中文。", nil, "中文。🌱", "中文。🌱终"]
    for offset in 1..<6 {
        var stream = CompletionStream(structured: true)
        let first = #"{"transformed_text":""# + String(escapes[0].prefix(offset))
        #expect(try stream.receive(sse(first), elapsed: .zero) == .skip)
        for index in escapes.indices {
            let next = index + 1 < escapes.count ? String(escapes[index + 1].prefix(offset)) : #""}"#
            let fragment = String(escapes[index].dropFirst(offset)) + next
            let event = try stream.receive(sse(fragment), elapsed: .milliseconds((index + 1) * 40))
            let frame = expected[index].map(CompletionStream.Event.preview) ?? .skip
            #expect(event == frame)
        }
        _ = try stream.receive("data: [DONE]")
        #expect(try stream.finish().text == "中文。🌱终")
    }
}

@Test func repeatedPartialEscapesOnlyRevealCompleteNewText() {
    var parser = StructuredPreview()
    parser.append(#"{"transformed_text":"第一行\"#)
    #expect(parser.snapshot() == nil)
    parser.append(#"n第二行\"#)
    #expect(parser.snapshot() == "第一行\n第二行")
    parser.append("uD83C")
    #expect(parser.snapshot() == nil)
    parser.append(#"\uDF31"}"#)
    #expect(parser.snapshot() == "第一行\n第二行🌱")
    #expect(parser.snapshot() == nil)
}

@Test func paddedStructuredRepliesShowTextBeforeCompletion() throws {
    let padding = String(repeating: " \t\r\n", count: 32)
    let fence = String(repeating: "\u{60}", count: 3)
    let open = #"{"transformed_text":""#
    for (prefix, suffix) in [("", ""), (fence + "json\r\n", "\n" + fence)] {
        var stream = CompletionStream(structured: true)
        for piece in [padding, prefix, padding, open] {
            #expect(try stream.receive(sse(piece), elapsed: .zero) == .skip)
        }
        #expect(try stream.receive(sse("稿件"), elapsed: .milliseconds(1)) == .preview("稿件"))
        #expect(try stream.receive(sse(" 🌱"), elapsed: .milliseconds(35)) == .preview("稿件 🌱"))
        let end = #""}"# + suffix
        #expect(try stream.receive(sse(end), elapsed: .milliseconds(70)) == .skip)
        _ = try stream.receive("data: [DONE]")
        let result = try stream.finish()
        #expect(result.text == "稿件 🌱")
        let raw = padding + prefix + padding + open + "稿件 🌱" + end
        #expect(result.raw.utf8.elementsEqual(raw.utf8))
    }
    for prefix in ["Unrelated", fence + "js" + padding + "on\n"] {
        var preview = StructuredPreview()
        preview.append(prefix + padding + open + #"hidden"}"#)
        #expect(preview.snapshot() == nil)
    }
}
