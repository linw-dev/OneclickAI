import Foundation

/// Incremental Chat Completions decoding. Every delta contributes to the result.
/// Only presentation snapshots are coalesced, before crossing to the main actor.
struct CompletionStream {
    enum Event: Equatable {
        case skip
        case preview(String)
        case done
    }

    private let structured: Bool
    private let start = ContinuousClock.now
    private var lastPreview: Duration?
    private var plainResponse = ""
    private var structuredText = StructuredPreview()
    private var receivedStreamData = false
    private var receivedCompletion = false
    private var accumulated = CompletionDecoder.ReplyText()

    init(structured: Bool) {
        self.structured = structured
    }

    mutating func receive(_ line: String, elapsed: Duration? = nil) throws -> Event {
        let line = line.drop(while: { $0.isWhitespace || $0 == "\u{feff}" })
        guard !line.isEmpty else { return .skip }

        // Some compatible servers ignore stream=true and reply with a single JSON document.
        if !plainResponse.isEmpty || line.first == "{" {
            guard !receivedStreamData else { throw AIServiceError.invalidResponse }
            plainResponse.append(contentsOf: line)
            plainResponse.append("\n")
            return .skip
        }
        guard line.hasPrefix("data:") else {
            if line.hasPrefix("event:"), line.dropFirst(6).trimmingCharacters(in: .whitespaces) == "error" {
                throw CompletionDecoder.providerError
            }
            return .skip
        }
        // Strip only the SSE field prefix. "data:" can be part of generated text.
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines)
        if payload == "[DONE]" {
            receivedCompletion = true
            return .done
        }
        guard !payload.isEmpty else { return .skip }
        let event = try CompletionDecoder.decode(Data(payload.utf8))
        receivedStreamData = true
        if event.finished { receivedCompletion = true }
        guard let delta = event.content, !delta.value.isEmpty else { return .skip }
        if structured { structuredText.append(accumulated.value.isEmpty ? delta.envelope : delta.value) }
        accumulated.append(delta)
        // A restored marker by itself must not consume the next visible frame.
        if delta.value.unicodeScalars.allSatisfy({ $0 == "\u{feff}" }) { return .skip }
        let time = elapsed ?? start.duration(to: .now)
        if let lastPreview, time - lastPreview < .milliseconds(33) { return .skip }
        // An envelope or a partial escape has no visible frame to throttle.
        let preview = structured ? structuredText.snapshot() : accumulated.value
        guard let preview else { return .skip }
        lastPreview = time
        return .preview(preview)
    }

    func finish() throws -> (text: String, raw: String) {
        if !plainResponse.isEmpty {
            return try CompletionDecoder.complete(in: Data(plainResponse.utf8), structured: structured)
        }
        guard receivedCompletion else { throw CompletionDecoder.incompleteStream }
        return try CompletionDecoder.finalize(accumulated, structured: structured)
    }
}

enum CompletionDecoder {
    static var providerError: AIServiceError {
        .message(tr("供应商返回错误，请检查模型与鉴权配置。"))
    }

    static var incompleteStream: AIServiceError {
        .message(tr("流式响应提前结束，未写回不完整的内容。请重试或关闭流式输出。"))
    }

    // Some Foundation versions strip a leading U+FEFF inside JSON string values.
    // Keep the previous bytes only when the protected parse proves one was lost.
    struct ReplyText {
        private(set) var value: String
        private(set) var original: String?

        fileprivate init(_ text: String = "", checking other: Any? = nil) {
            value = text
            // The two direct Foundation values are UTF-16. Literal comparison
            // also distinguishes canonically equivalent but different spellings.
            guard let copy = other as? NSString, copy.length >= 2,
                  copy.character(at: 0) == 0x21, copy.character(at: 1) == 0xfeff,
                  copy.compare(text, options: .literal,
                               range: NSRange(location: 2, length: copy.length - 2)) == .orderedSame else { return }
            original = text
            value = copy.substring(from: 1)
        }

        fileprivate mutating func append(_ fragment: Self) {
            if value.isEmpty {
                self = fragment
                return
            }
            if original == nil, fragment.original != nil { original = value }
            original?.append(fragment.original ?? fragment.value)
            value.append(fragment.value)
        }

        // Only a restored marker at the start of the entire response can prefix
        // an envelope. Leave the original raw reply and interior markers intact.
        fileprivate var envelope: String {
            guard let original, original.unicodeScalars.first != "\u{feff}",
                  value.unicodeScalars.first == "\u{feff}" else { return value }
            return (value as NSString).substring(from: 1)
        }
    }

    static func complete(in data: Data, structured: Bool) throws -> (text: String, raw: String) {
        let reply = try decode(data, standalone: true).content ?? ReplyText()
        return try finalize(reply, structured: structured)
    }

    static func decode(_ data: Data, standalone: Bool = false) throws -> (content: ReplyText?, finished: Bool) {
        if data.count >= 16_384 { try Task.checkCancellation() }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIServiceError.invalidResponse
        }
        if let error = object["error"], !(error is NSNull) {
            throw CompletionDecoder.providerError
        }
        let checked = try protectedObject(in: data)
        var finished = false
        if let choices = object["choices"] as? [[String: Any]], !choices.isEmpty {
            // A stream can interleave alternatives, even one per event. Only
            // choice zero can contribute text or finish the selected reply.
            // Older providers omit indices and put their first choice first.
            let primary = choices.firstIndex { $0["index"] as? Int == 0 }
            guard let index = primary ?? (choices.allSatisfy { $0["index"] == nil } ? 0 : nil) else {
                return (nil, false)
            }
            let choice = choices[index]
            let copies = checked?["choices"] as? [[String: Any]]
            let copy = copies?.count == choices.count ? copies?[index] : nil
            if let reason = choice["finish_reason"] as? String, !reason.isEmpty {
                switch reason {
                case "stop", "end_turn": finished = true
                case "length", "max_tokens":
                    throw AIServiceError.message(tr("输出达到 Token 上限，已停止自动写回。请提高上限或缩短输入。"))
                case "content_filter": throw AIServiceError.message(tr("供应商拦截了本次输出。"))
                default: throw AIServiceError.message(tr("模型未正常结束文本输出，已停止自动写回。"))
                }
            }
            // Complete messages may omit finish_reason. A lone, unfinished
            // streaming chunk cannot stand in for a whole JSON response.
            if standalone, !finished,
               choice["delta"] is [String: Any] || object["object"] as? String == "chat.completion.chunk" {
                throw incompleteStream
            }
            for key in ["message", "delta"] {
                if let message = choice[key] as? [String: Any] {
                    if let refusal = message["refusal"] as? String, !refusal.isEmpty {
                        throw AIServiceError.message(tr("供应商拒绝了本次请求。"))
                    }
                    let other = copy?[key] as? [String: Any]
                    if let text = string(from: message["content"], checking: other?["content"]) {
                        return (text, finished)
                    }
                }
            }
            if let text = choice["text"] as? String { return (ReplyText(text, checking: copy?["text"]), finished) }
        }
        if let text = object["output_text"] as? String {
            return (ReplyText(text, checking: checked?["output_text"]), finished)
        }
        return (string(from: object["content"], checking: checked?["content"]), finished)
    }

    private static func string(from content: Any?, checking other: Any?) -> ReplyText? {
        if let text = content as? String { return ReplyText(text, checking: other) }
        guard let parts = content as? [[String: Any]] else { return nil }
        let copies = other as? [[String: Any]]
        var result: ReplyText?
        for (index, part) in parts.enumerated() {
            guard let text = (part["text"] ?? part["content"]) as? String else { continue }
            let copy = copies?.count == parts.count ? copies?[index] : nil
            let fragment = ReplyText(text, checking: copy?["text"] ?? copy?["content"])
            if result == nil { result = fragment }
            else { result?.append(fragment) }
        }
        return result
    }

    // The original parse has already validated the document. Only tag UTF-8
    // object string values. Never use the second parse to select a choice,
    // classify an error or decide whether a stream has finished.
    private static func protectedObject(in data: Data) throws -> [String: Any]? {
        if data.count >= 16_384 { try Task.checkCancellation() }
        let tagged = data.withUnsafeBytes { bytes -> Data? in
            // UTF-16 and UTF-32 JSON objects always have a zero in the first four bytes.
            guard bytes.count >= 4, let base = bytes.baseAddress, !bytes.prefix(4).contains(0),
                  memchr(base, 0xef, bytes.count) != nil || memchr(base, 0x5c, bytes.count) != nil else { return nil }
            var copied = 0
            var copy = Data()
            let end = bytes.count - 4
            var start = 0
            // Scan nearby punctuation together and skip long spans between colons.
            while start < end {
                let stop = min(end, start + 64)
                // The next byte must be JSON whitespace or a quote.
                for colon in start..<stop where bytes[colon] == 0x3a && bytes[colon + 1] <= 0x22 {
                    guard let i = marker(in: bytes, after: colon) else { continue }
                    if copied == 0 { copy.reserveCapacity(bytes.count + 1) }
                    copy.append(contentsOf: bytes[copied..<i])
                    copy.append(0x21) // "!" prevents the parser from treating U+FEFF as a BOM.
                    copied = i
                }
                guard stop < end, let next = memchr(base + stop, 0x3a, end - stop) else { break }
                start = base.distance(to: next)
            }
            guard copied > 0 else { return nil }
            copy.append(contentsOf: bytes[copied...])
            return copy
        }
        guard let tagged else { return nil }
        try Task.checkCancellation()
        return try? JSONSerialization.jsonObject(with: tagged) as? [String: Any]
    }

    private static func marker(in bytes: UnsafeRawBufferPointer, after colon: Int) -> Int? {
        var quote = colon + 1
        while quote < bytes.count, [9, 10, 13, 32].contains(bytes[quote]) { quote += 1 }
        // A quote inside a string would be escaped, never directly after the colon.
        guard quote + 3 < bytes.count, bytes[quote] == 0x22 else { return nil }
        let i = quote + 1
        if bytes[i] == 0xef, bytes[i + 1] == 0xbb, bytes[i + 2] == 0xbf { return i }
        // JSON requires lowercase u but either case for the four hex digits.
        guard i + 5 < bytes.count, bytes[i] == 0x5c, bytes[i + 1] == 0x75,
              bytes[i + 2] | 32 == 0x66, bytes[i + 3] | 32 == 0x65,
              bytes[i + 4] | 32 == 0x66, bytes[i + 5] | 32 == 0x66 else { return nil }
        return i
    }

    private static let blank = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{feff}"))

    static func finalize(_ raw: String, structured: Bool = false) throws -> (text: String, raw: String) {
        (try transformed(raw, structured: structured) ?? raw, raw)
    }

    fileprivate static func finalize(_ reply: ReplyText, structured: Bool) throws -> (text: String, raw: String) {
        guard let original = reply.original else { return try finalize(reply.value, structured: structured) }
        // A marker restored at a delta boundary can alter JSON syntax or keys.
        // Require both envelopes to agree and never turn a rejection into output.
        let envelope = reply.envelope
        // Only insertions are possible. If removing the initial marker restored
        // the original length, the envelope is identical and needs just one parse.
        if original.utf16.count == envelope.utf16.count {
            return (try transformed(original, structured: structured) ?? reply.value, reply.value)
        }
        let before = try transformed(original, structured: structured, recover: false)
        let after = try transformed(envelope, structured: structured)
        switch (before, after) {
        case (nil, nil): break
        case let (old?, new?) where onlyAddedMarkers(to: old, in: new): break
        default: throw AIServiceError.invalidResponse
        }
        return (after ?? reply.value, reply.value)
    }

    private static func onlyAddedMarkers(to old: String, in new: String) -> Bool {
        if old.utf16.count == new.utf16.count {
            return (new as NSString).compare(old, options: .literal) == .orderedSame
        }
        var iter = old.unicodeScalars.makeIterator()
        var next = iter.next()
        for scalar in new.unicodeScalars {
            if scalar == next { next = iter.next() }
            else if scalar != "\u{feff}" { return false }
        }
        return next == nil
    }

    private static func transformed(_ raw: String, structured: Bool, recover: Bool = true) throws -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.unicodeScalars.contains(where: { !blank.contains($0) }) else { throw AIServiceError.emptyResponse }
        // Keep a String so Data can transcode a bridged Foundation response directly.
        var candidate = text
        if text.hasSuffix("```"), let newline = text.firstIndex(where: \.isNewline),
           ["```json", "```"].contains(text[..<newline].lowercased()) {
            let body = text[text.index(after: newline)...].dropLast(3)
            // Avoid bridging a native response merely to slice off the fence.
            candidate = text.isContiguousUTF8 ? String(body)
                : (text as NSString).substring(with: NSRange(body.startIndex..<body.endIndex, in: text))
        }
        if candidate.drop(while: \.isWhitespace).first == "{" {
            try Task.checkCancellation()
            let data = Data(candidate.utf8)
            if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let original = object["transformed_text"] as? String {
                let copy = recover ? try protectedObject(in: data)?["transformed_text"] : nil
                let transformed = ReplyText(original, checking: copy).value
                guard transformed.unicodeScalars.contains(where: { !blank.contains($0) }) else {
                    throw AIServiceError.emptyResponse
                }
                return transformed
            }
        }
        if structured {
            throw AIServiceError.message(tr("供应商没有返回完整的 transformed_text 字段。请检查模型，或关闭 Structured Output 后重试。"))
        }
        // Fences and indentation in ordinary Markdown/code are user content.
        return nil
    }
}
