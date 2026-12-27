import Foundation
import Testing
@testable import OneclickAI

func sse(_ text: String) throws -> String {
    let data = try JSONSerialization.data(withJSONObject: ["choices": [["delta": ["content": text]]]])
    return "data: " + String(decoding: data, as: UTF8.self)
}

@Test func streamPreservesUnicodeLiteralsAndFinalTail() throws {
    var stream = CompletionStream(structured: false)
    #expect(try stream.receive(": keep-alive") == .skip)
    #expect(try stream.receive(#"data: {"choices":[{"delta":{"role":"assistant"}}]}"#) == .skip)
    #expect(try stream.receive(sse("data: 🍵"), elapsed: .zero) == .preview("data: 🍵"))
    #expect(try stream.receive(sse("\n中文"), elapsed: .milliseconds(5)) == .skip)
    #expect(try stream.receive(sse(" data:"), elapsed: .milliseconds(34)) == .preview("data: 🍵\n中文 data:"))
    #expect(try stream.receive(sse("!"), elapsed: .milliseconds(35)) == .skip)
    #expect(try stream.receive("data: [DONE]") == .done)
    #expect(try stream.finish().text == "data: 🍵\n中文 data:!")
}

@Test func compactAndPaddedSSEObjectsUseTheSameValidation() throws {
    let object = #"{"choices":[{"index":1,"text":"other","finish_reason":"length"},"# +
        #"{"index":0,"delta":{"content":[{"text":"  data: "},{"content":"\uFEFFe\u0301 🍵 "}]}}]}"#
    let expected = "  data: \u{feff}e\u{301} 🍵 "
    for (before, after) in [("", ""), (" ", ""), ("\t", " "), ("\u{2009}", "\u{a0}")] {
        var stream = CompletionStream(structured: false)
        let prefix = "data:" + before
        let frame = try stream.receive(prefix + object + after)
        guard case .preview(let value) = frame else {
            Issue.record("Expected the selected alternative")
            continue
        }
        #expect(value.utf8.elementsEqual(expected.utf8))
        #expect(try stream.receive("data: [DONE]") == .done)
        let result = try stream.finish()
        #expect(result.text.utf8.elementsEqual(expected.utf8))
        #expect(result.raw.utf8.elementsEqual(expected.utf8))

        for invalid in [#"{"content":"ignored","other":"\ud800"}"#,
                        #"{"choices":[{"delta":{"refusal":"no","content":"ignored"}}]}"#,
                        #"{"error":true,"content":"ignored"}"#] {
            var rejected = CompletionStream(structured: false)
            #expect(throws: AIServiceError.self) { try rejected.receive(prefix + invalid + after) }
        }
    }
}

@Test func structuredPreviewHidesEnvelopesAndSplitEscapes() throws {
    var stream = CompletionStream(structured: true)
    #expect(try stream.receive(sse(#"{"transformed_text":"line\n\"ok\""#), elapsed: .zero) == .preview("line\n\"ok\""))
    #expect(try stream.receive(sse(#"\uD83D"#), elapsed: .milliseconds(40)) == .skip)
    #expect(try stream.receive(sse(#"\uDE80"}"#), elapsed: .milliseconds(80)) == .preview("line\n\"ok\"🚀"))
    _ = try stream.receive("data: [DONE]")
    #expect(try stream.finish().text == "line\n\"ok\"🚀")
}

@Test func plainCompletionWhenServerIgnoresStreamFlag() throws {
    var stream = CompletionStream(structured: false)
    _ = try stream.receive("{")
    _ = try stream.receive(#""choices": [{"message":{"content":[{"text":"你好"},{"content":" 🌍"}]}}]"#)
    _ = try stream.receive("}")
    #expect(try stream.finish().text == "你好 🌍")
}

@Test func doesNotWriteBackIncompleteOrMalformedStreams() throws {
    var stream = CompletionStream(structured: false)
    _ = try stream.receive(sse("start"))
    #expect(throws: AIServiceError.self) { try stream.finish() }
    #expect(throws: AIServiceError.self) { try CompletionDecoder.finalize(#"{"transformed_text":"cut"#, structured: true) }
    #expect(throws: AIServiceError.self) { try stream.receive("data: {bad json") }
    #expect(throws: AIServiceError.self) { try stream.receive(#"data: {"error":{"message":"service down"}}"#) }
    #expect(throws: AIServiceError.self) { try stream.receive(#"data: {"choices":[{"finish_reason":"length"}]}"#) }
    #expect(throws: AIServiceError.self) { try CompletionDecoder.finalize("  ") }
    #expect(throws: AIServiceError.self) { try CompletionDecoder.finalize(#"{"transformed_text":" "}"#) }
}

@Test func codeBlocksStayIntact() throws {
    let fence = String(repeating: "\u{0060}", count: 3)
    let markdown = "\(fence)swift\nprint(\"test\")\n\(fence)\n\n\(fence)sh\npwd\n\(fence)"
    #expect(try CompletionDecoder.finalize(markdown).text == markdown)
    #expect(try CompletionDecoder.finalize("    print(1)\n").text == "    print(1)\n")
    #expect(try CompletionDecoder.finalize(#"{"transformed_text":"   some text\n"}"#).text == "   some text\n")
    let structured = "\(fence)json\n{\"transformed_text\":\"Ready\"}\n\(fence)"
    #expect(try CompletionDecoder.finalize(structured).text == "Ready")
}

@Test func twoRecentFramesSurviveSplitGraphemesAcrossTheReuseLimit() {
    let count = 1_024 * 1_024 - 24
    var text = String(repeating: "x", count: count)
    var expected = Data(repeating: 0x78, count: count)
    var buffer = StreamPreviewBuffer()
    var held = [(String, Int)]()
    for piece in ["", "e", "\u{301}", "👩", "🏽", "\u{200d}", "💻", "🇨", "🇳", "\r", "\n", "终"] {
        buffer.prepareAppend(to: &text)
        text.append(piece)
        expected.append(contentsOf: piece.utf8)
        #expect(Data(text.utf8) == expected)
        for (frame, length) in held { #expect(Data(frame.utf8) == expected.prefix(length)) }
        buffer.didPublish(text)
        held.append((text, expected.count))
        if held.count > 2 { held.removeFirst() }
    }
}

@Test(arguments: [false, true])
func retainedPreviewsSurviveSplitGraphemesAndLargeJumps(structured: Bool) throws {
    let pieces = [
        String(repeating: "x", count: 16_384), "e", "\u{301}", "👩", "🏽", "\u{200d}", "💻", "\u{feff}中",
        String(repeating: "r", count: 4_097), "a", "b", String(repeating: "z", count: 65_537), "🇨", "🇳", "end",
    ]
    var stream = CompletionStream(structured: structured)
    var held = [(String, Data)]()
    var expected = ""
    var raw = ""
    for (index, piece) in pieces.enumerated() {
        var delta = piece
        if structured && index == 0 { delta = #"{"transformed_text":""# + delta }
        if structured && index == pieces.count - 1 { delta += #""}"# }
        expected.append(piece)
        raw.append(delta)
        let event = try stream.receive(sse(delta), elapsed: .milliseconds(index * 40))
        guard case .preview(let value) = event else {
            Issue.record("A complete visible scalar should be published")
            return
        }
        #expect(value.utf8.elementsEqual(expected.utf8))
        if index.isMultiple(of: 3) { held.append((value, Data(expected.utf8))) }
    }
    #expect(try stream.receive("data: [DONE]") == .done)
    let result = try stream.finish()
    #expect(result.text.utf8.elementsEqual(expected.utf8))
    #expect(result.raw.utf8.elementsEqual(raw.utf8))
    for (frame, bytes) in held { #expect(frame.utf8.elementsEqual(bytes)) }
}

@Test func streamBurstDoesNotQueueOneUIUpdatePerToken() throws {
    var stream = CompletionStream(structured: false)
    let delta = try sse("中 🌊")
    var previews = 0
    for tick in 0..<10_000 {
        if case .preview = try stream.receive(delta, elapsed: .microseconds(tick * 100)) { previews += 1 }
    }
    #expect(previews == 31)
    _ = try stream.receive(#"data: {"choices":[{"finish_reason":"stop"}]}"#)
    #expect(try stream.finish().text == String(repeating: "中 🌊", count: 10_000))
}

@Test(arguments: ["stop", "end_turn"])
func selectedStopNeverCompletesLaterText(_ reason: String) throws {
    let last = #"data: {"choices":[{"index":0,"delta":{"content":"稿件"},"finish_reason":"\#(reason)"}]}"#
    var stream = CompletionEvents(structured: false, maximumEvent: 1024)
    #expect(try stream.receive(last, elapsed: .zero) == .preview("稿件"))
    let other = #"data: {"choices":[{"index":1,"error":true,"text":"other","finish_reason":"length"}]}"#
    for metadata in [other, #"data: {"choices":[],"usage":{"total_tokens":5}}"#,
                     #"data: {"choices":[{"index":0,"delta":{"content":""},"finish_reason":null}]}"#] {
        #expect(try stream.receive(metadata) == .skip)
    }
    var withoutDone = stream
    #expect(try withoutDone.finish().text == "稿件")
    for late in [try sse(" late"), last, #"data: {"content":"late"}"#] {
        var broken = stream
        #expect(throws: AIServiceError.self) { try broken.receive(late, elapsed: .milliseconds(40)) }
    }
    #expect(try stream.receive("data: [DONE]") == .done)
    #expect(try stream.finish().text == "稿件")
}

@Test(arguments: [
    #"{"choices":[{"index":0,"error":{"message":"private sample"}}]}"#,
    #"{"choices":[{"finish_reason":{"type":"length"}}]}"#,
    #"{"choices":[{"delta":{"content":"more"}},42]}"#,
    #"{"finish_reason":"length"}"#,
    #"{"content":"incomplete","finish_reason":"max_tokens"}"#,
    #"{"output_text":"filtered","finish_reason":"content_filter"}"#,
])
func failedEventsCannotTurnAPreviewIntoACompletedReply(_ failure: String) throws {
    let preview = try sse("partial")
    var stream = CompletionEvents(structured: false, maximumEvent: 1024)
    #expect(try stream.receive(preview, elapsed: .zero) == .preview("partial"))
    do {
        _ = try stream.receive("data: " + failure)
        _ = try stream.receive("data: [DONE]")
        _ = try stream.finish()
        Issue.record("A failed response was accepted")
    } catch let error as AIServiceError {
        #expect(!error.localizedDescription.contains("private sample"))
    }
}

@Test func choiceSelectionValidatesTheWholeArrayAndKeepsTheFirstMatch() throws {
    for body in [
        #"{"choices":[{"index":0,"text":"first"},{"index":0,"text":"later"}]}"#,
        #"{"choices":[{"text":"first"},{"text":"later"}]}"#,
        #"{"choices":[{"text":"unindexed"},{"index":0,"text":"first"}]}"#,
        #"{"choices":[],"content":"first"}"#,
    ] {
        #expect(try CompletionDecoder.complete(in: Data(body.utf8), structured: false).text == "first")
    }
    let missing = #"{"choices":[{"text":"unindexed"},{"index":1,"text":"other"}],"content":"fallback"}"#
    let event = try CompletionDecoder.decode(Data(missing.utf8))
    #expect(event.content == nil && !event.finished)
    let broken = #"{"choices":[{"index":0,"text":"first"},false]}"#
    #expect(throws: AIServiceError.self) { try CompletionDecoder.decode(Data(broken.utf8)) }
}

@Test func compatibleTextFallbackStillRequiresACompleteResponse() throws {
    for field in ["content", "output_text"] {
        for metadata in [#""object":"chat.completion.chunk""#, #""finish_reason":"length""#] {
            let body = Data(#"{"\#(field)":"unfinished",\#(metadata)}"#.utf8)
            #expect(throws: AIServiceError.self) { try CompletionDecoder.complete(in: body, structured: false) }
        }
        let body = Data(#"{"\#(field)":"complete"}"#.utf8)
        #expect(try CompletionDecoder.complete(in: body, structured: false).text == "complete")
    }
}

@Test(arguments: [
    #"{"delta":{"content":42}}"#,
    #"{"message":{"content":{"text":"private sample"}},"text":"fallback"}"#,
    #"{"delta":{"content":[{"text":"A"},false]}}"#,
    #"{"delta":{"content":[{"text":"A"},{"type":"text","text":9},{"text":"B"}]}}"#,
    #"{"delta":{"content":[null,{"content":false}]}}"#,
    #"{"message":{"content":[{"text":"A"},{"type":"refusal","refusal":"private sample"}]}}"#,
    #"{"delta":{"content":[{"type":"refusal","refusal":"private sample","text":"ignored"}]}}"#,
    #"{"message":true,"delta":{"content":"fallback"}}"#,
    #"{"delta":"private sample"}"#,
    #"{"text":false,"finish_reason":"stop"}"#,
    #"{"index":1,"text":"other"},{"index":0,"delta":{"content":false}}"#,
])
func malformedSelectedTextFailsBeforePublishingAnotherPreview(_ choices: String) throws {
    var stream = CompletionEvents(structured: false, maximumEvent: 1024)
    #expect(try stream.receive(sse("partial"), elapsed: .zero) == .preview("partial"))
    let line = #"data: {"choices":[\#(choices)]}"#
    do {
        _ = try stream.receive(line, elapsed: .milliseconds(40))
        Issue.record("Malformed content must fail before [DONE]")
    } catch let error as AIServiceError {
        #expect(!error.localizedDescription.contains("private sample"))
    }
}

@Test func invalidMessagePartCannotLeaveAPartialJSONReply() {
    let body = #"{"choices":[{"message":{"content":[{"text":"start"},{"type":"text","text":[]}]}}]}"#
    #expect(throws: AIServiceError.self) {
        try CompletionDecoder.complete(in: Data(body.utf8), structured: false)
    }
}

@Test func selectedContentStillAllowsNullsMetadataAndOpaqueParts() throws {
    var stream = CompletionEvents(structured: false, maximumEvent: 1024)
    let parts = #"[{"text":"A"},{"type":"audio","content":{}},{"text":null,"content":"ignored"},{"content":"B"}]"#
    for choices in [
        #"{"message":null,"delta":{"role":"assistant","content":null},"text":null}"#,
        #"{"delta":{"content":[{"text":"ignored"},null]},"text":"1"}"#,
        #"{"delta":{"content":{"type":"future","payload":true}}}"#,
        #"{"index":1,"message":false},{"index":0,"delta":{"content":\#(parts)}}"#,
        #"{"message":{"content":"2"},"delta":false},{"text":false}"#,
    ] {
        _ = try stream.receive(#"data: {"choices":[\#(choices)]}"#)
    }
    #expect(try stream.receive("data: [DONE]") == .done)
    #expect(try stream.finish().text == "1AB2")
}

@Test func endpointsAndRequestIdentity() throws {
    var first = AIServiceConfig.preset(kind: .openAI, priority: 0)
    first.baseURL = "https://api.example.test/Deployment?version=1"
    #expect(first.endpointURLString == "https://api.example.test/Deployment/chat/completions?version=1")
    #expect(try HTTPTransport.endpoint(first.endpointURLString).host == "api.example.test")
    for invalid in ["", "/v1", "file:///private/file", "https://user:pwd@example.org", "https://example.org/#hidden",
                    "https://a.test:0", "http://a.test:88888", "http://a.test:", "https://bad url.test", "https://bad%20url.test"] {
        #expect(throws: AIServiceError.self) { try HTTPTransport.endpoint(invalid) }
    }
    #expect(throws: AIServiceError.self) { try HTTPTransport.validateHeader(name: "X-Field", value: "a\r\nb") }
    #expect(throws: AIServiceError.self) { try HTTPTransport.validateHeader(name: "Content-Length", value: "900") }

    var second = first
    second.id = UUID()
    second.displayName = "Another name"
    var agent = AIAgent.defaults[0]
    let id = try OpenAICompatibleService(config: first).requestIdentity(for: agent)
    #expect(try OpenAICompatibleService(config: second).requestIdentity(for: agent) == id)
    var override = AgentServiceParameterOverride.fromDefinition(second.modelParameters[0])
    override.doubleValue = 0.93
    agent.serviceBindings = [.init(serviceID: second.id, parameterOverrides: [override])]
    #expect(try OpenAICompatibleService(config: second).requestIdentity(for: agent) != id)
    agent.serviceBindings = []
    second.baseURL = first.baseURL.lowercased()
    #expect(try OpenAICompatibleService(config: second).requestIdentity(for: agent) != id)
}

@Test func requestIdentityRetainsAuthorizationSpellingAndIgnoresASCIIHeaderCase() throws {
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    provider.credential = CredentialReference(id: provider.id, endpoint: provider.endpointURLString)
    let agent = AIAgent.defaults[0]
    func identity(_ service: AIServiceConfig) throws -> OpenAICompatibleService.RequestIdentity {
        try OpenAICompatibleService(config: service).requestIdentity(for: agent)
    }
    provider.apiKeyPrefix = "Café "
    let before = try identity(provider)
    provider.apiKeyHeaderName = "authorization"
    #expect(try identity(provider) == before)
    provider.apiKeyPrefix = "Cafe\u{301} "
    #expect(try identity(provider) != before)
}

@Test func providerBaseURLDoesNotSilentlyRepairInvalidInput() throws {
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    for address in ["https://a.test/with space", "https://a.test/v1\\extra", "https://a.test:/v1",
                    "https://a.test:9999999999999999999999999/v1", "http://[::1]:0", "http://[::1]:/v1"] {
        service.baseURL = address
        #expect(throws: AIServiceError.self) { try HTTPTransport.endpoint(service.endpointURLString) }
        #expect(CredentialReference(endpoint: service.endpointURLString).origin == nil)
    }
    for address in ["http://[::1]/v1", "http://[::1]:11434/v1", "https://api.example.test:65535/test%20path"] {
        service.baseURL = address
        let url = try HTTPTransport.endpoint(service.endpointURLString)
        #expect(url.absoluteString == address + "/chat/completions")
    }
}
