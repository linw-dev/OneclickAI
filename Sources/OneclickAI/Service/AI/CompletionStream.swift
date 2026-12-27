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
    private var previews = StreamPreviewBuffer()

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
        // A JSON object with braces at both ends needs no String trimming
        // after SSE's optional space. Still validate the complete document.
        let field = line.dropFirst(5)
        var bytes = field.utf8
        if bytes.first == 0x20 { bytes = bytes.dropFirst() }
        let payload: Data
        if bytes.first == 0x7b, bytes.last == 0x7d {
            payload = Data(bytes)
        } else {
            let text = field.trimmingCharacters(in: .whitespacesAndNewlines)
            if text == "[DONE]" {
                receivedCompletion = true
                return .done
            }
            guard !text.isEmpty else { return .skip }
            payload = Data(text.utf8)
        }
        let event = try CompletionDecoder.decode(payload)
        receivedStreamData = true
        // Usage, empty deltas and other choices may follow the selected stop.
        // New text cannot borrow that stop or be appended to a completed reply.
        if receivedCompletion, let late = event.content, !late.value.isEmpty {
            throw CompletionDecoder.unexpectedFinish
        }
        if event.finished { receivedCompletion = true }
        guard let delta = event.content, !delta.value.isEmpty else { return .skip }
        if structured { structuredText.append(accumulated.value.isEmpty ? delta.envelope : delta.value) }
        else { accumulated.prepareAppend(using: &previews) }
        accumulated.append(delta)
        // A restored marker by itself must not consume the next visible frame.
        if delta.value.unicodeScalars.allSatisfy({ $0 == "\u{feff}" }) { return .skip }
        // Keep the blank prefix without publishing it as an actionable reply.
        if !structured && lastPreview == nil {
            guard CompletionDecoder.hasReplyContent(delta.value) else { return .skip }
        }
        let time = elapsed ?? start.duration(to: .now)
        if let lastPreview, time - lastPreview < .milliseconds(33) { return .skip }
        // An envelope or a partial escape has no visible frame to throttle.
        let preview = structured ? structuredText.snapshot() : accumulated.value
        guard let preview else { return .skip }
        lastPreview = time
        if !structured { previews.didPublish(preview) }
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

/// Only append to the corresponding text. The displayed String stays shared
/// until the next preview replaces it. Swift still preserves older snapshots
/// when a client retains more than one frame.
struct StreamPreviewBuffer {
    private enum Preparation { case none, reserve, reuse }
    private var next = Preparation.none
    private var spare = ""
    private var older = ""
    private var publishedBytes = 0

    mutating func didPublish(_ text: String) {
        // Avoid traversing a bridged string, and leave short replies and
        // infrequent large updates to Swift's normal growth policy.
        let count = text.isContiguousUTF8 ? text.utf8.count : 0
        let growth = count - publishedBytes
        publishedBytes = count
        if count < 16_384 || !(1...65_536).contains(growth) {
            next = .none
        } else {
            next = growth <= 4_096 ? .reuse : .reserve
        }
        if next != .reuse {
            spare = ""
            older = ""
        }
    }

    mutating func prepareAppend(to text: inout String) {
        guard next != .none else { return }
        defer { next = .none }
        // Grow geometrically so shared snapshots do not allocate a different
        // buffer size for every frame. Only keep a spare for small changes.
        let capacity = 1 << (Int.bitWidth - publishedBytes.leadingZeroBitCount)
        if next == .reserve {
            text.reserveCapacity(capacity)
            return
        }
        // A consumer may still hold the two most recent previews. Wait one
        // more frame to reuse their storage while buffers fit within 1 MiB.
        if capacity <= 1_024 * 1_024 { swap(&spare, &older) }
        else { older = "" }
        guard !spare.isEmpty else {
            spare = text
            return
        }
        // A former end is still a scalar boundary but can now lie inside a
        // grapheme, for example before a newly appended combining mark.
        let start = text.utf8.index(text.startIndex, offsetBy: spare.utf8.count)
        spare.reserveCapacity(capacity)
        spare.append(contentsOf: Substring(text.unicodeScalars[start...]))
        swap(&text, &spare)
    }
}

enum CompletionDecoder {
    static var providerError: AIServiceError {
        .message(tr("供应商返回错误，请检查模型与鉴权配置。"))
    }

    static var incompleteStream: AIServiceError {
        .message(tr("流式响应提前结束，未写回不完整的内容。请重试或关闭流式输出。"))
    }

    fileprivate static var unexpectedFinish: AIServiceError {
        .message(tr("模型未正常结束文本输出，已停止自动写回。"))
    }

    // A leading U+FEFF (M) is encoded as M!M. Foundation returns !M
    // when it drops the first marker and M!M when it keeps it. Double
    // a real leading ! where it could be confused with either tag.
    struct ReplyText {
        private(set) var value: String
        private(set) var original: String?

        fileprivate init(_ text: String = "", tagged: Bool = false) {
            value = text
            guard tagged else { return }
            let field = text as NSString
            guard field.length >= 2 else { return }
            switch (field.character(at: 0), field.character(at: 1)) {
            case (0x21, 0xfeff):
                original = field.substring(from: 2)
                value = field.substring(from: 1)
            case (0xfeff, 0x21) where field.length >= 3 && field.character(at: 2) == 0xfeff:
                value = field.substring(from: 2)
            case (0x21, 0x21):
                value = field.substring(from: 1)
            default: break
            }
        }

        fileprivate var asParsed: String { original ?? value }

        fileprivate mutating func prepareAppend(using previews: inout StreamPreviewBuffer) {
            previews.prepareAppend(to: &value)
        }

        fileprivate mutating func append(_ fragment: Self) {
            if value.isEmpty {
                self = fragment
                return
            }
            if original == nil, fragment.original != nil { original = value }
            original?.append(fragment.asParsed)
            value.append(fragment.value)
        }

        // Only a restored marker at the start of the entire response can prefix
        // an envelope. Leave the original raw reply and interior markers intact.
        fileprivate var envelope: String {
            guard let original, original.unicodeScalars.first != "\u{feff}",
                  value.unicodeScalars.first == "\u{feff}" else { return value }
            // If that was the only insertion, the envelope is already available.
            if value.utf16.count == original.utf16.count + 1 { return original }
            return (value as NSString).substring(from: 1)
        }
    }

    static func complete(in data: Data, structured: Bool) throws -> (text: String, raw: String) {
        let reply = try decode(data, standalone: true).content ?? ReplyText()
        return try finalize(reply, structured: structured)
    }

    static func decode(_ data: Data, standalone: Bool = false) throws -> (content: ReplyText?, finished: Bool) {
        guard let (object, tagged) = try parse(data) else { throw AIServiceError.invalidResponse }
        if let error = object["error"], !(error is NSNull) {
            throw CompletionDecoder.providerError
        }
        let rawChoices = object["choices"]
        let choice: NSDictionary?
        if let choices = rawChoices as? NSArray {
            // Keep Foundation's array. Check every entry even if choice zero
            // arrives first. Only an entirely unindexed list falls back to
            // the first item, as older compatible servers expect.
            var primary: NSDictionary?
            var first: NSDictionary?
            var indexed = false
            for index in 0..<choices.count {
                guard let candidate = choices[index] as? NSDictionary else { throw unexpectedFinish }
                if index == 0 { first = candidate }
                if primary == nil, let number = candidate["index"] {
                    indexed = true
                    if number as? Int == 0 { primary = candidate }
                }
            }
            if indexed && primary == nil { return (nil, false) }
            choice = primary ?? first
        } else {
            guard rawChoices == nil || rawChoices is NSNull else { throw unexpectedFinish }
            choice = nil
        }
        if let error = choice?["error"], !(error is NSNull) { throw providerError }
        var finished = false
        if let field = (choice ?? object)["finish_reason"], !(field is NSNull) {
            guard let reason = metadata(field, tagged: tagged) else { throw unexpectedFinish }
            switch reason {
            case "": break
            // Reject explicit failures on top-level text too, but only a
            // selected choice can complete a stream without [DONE].
            case "stop", "end_turn": finished = choice != nil
            case "length", "max_tokens":
                throw AIServiceError.message(tr("输出达到 Token 上限，已停止自动写回。请提高上限或缩短输入。"))
            case "content_filter": throw AIServiceError.message(tr("供应商拦截了本次输出。"))
            default: throw unexpectedFinish
            }
        }
        // Complete messages may omit finish_reason. A lone, unfinished
        // streaming chunk cannot stand in for a whole JSON response.
        if standalone, !finished,
           choice?["delta"] is NSDictionary || metadata(object["object"], tagged: tagged) == "chat.completion.chunk" {
            throw incompleteStream
        }
        if let choice {
            for key in ["message", "delta"] {
                guard let field = choice[key] else { continue }
                guard let message = field as? NSDictionary else {
                    if field is NSNull { continue }
                    throw unexpectedFinish
                }
                if let refusal = metadata(message["refusal"], tagged: tagged), !refusal.isEmpty { throw declined }
                if let text = try string(from: message["content"], tagged: tagged, inChoice: true) {
                    return (text, finished)
                }
            }
            if let field = choice["text"], !(field is NSNull) {
                guard let text = field as? String else { throw unexpectedFinish }
                return (ReplyText(text, tagged: tagged), finished)
            }
        }
        if let text = object["output_text"] as? String { return (ReplyText(text, tagged: tagged), finished) }
        return (try string(from: object["content"], tagged: tagged, inChoice: false), finished)
    }

    // Keep the original parser's interpretation of all protocol metadata.
    private static func metadata(_ field: Any?, tagged: Bool) -> String? {
        guard let text = field as? String else { return nil }
        return ReplyText(text, tagged: tagged).asParsed
    }

    private static var declined: AIServiceError {
        .message(tr("供应商拒绝了本次请求。"))
    }

    private static func string(from content: Any?, tagged: Bool, inChoice: Bool) throws -> ReplyText? {
        if let text = content as? String { return ReplyText(text, tagged: tagged) }
        guard let parts = content as? NSArray else {
            guard inChoice, let content, !(content is NSNull) else { return nil }
            if let block = content as? NSDictionary, let type = metadata(block["type"], tagged: tagged),
               type != "text", type != "refusal" { return nil }
            throw unexpectedFinish
        }
        var result: ReplyText?
        var hasNull = false
        for index in 0..<parts.count {
            let item = parts[index]
            guard let part = item as? NSDictionary else {
                guard inChoice else { return nil }
                guard item is NSNull else { throw unexpectedFinish }
                // A null placeholder previously hid this entire array. Keep that
                // fallback while checking the remaining entries for errors.
                hasNull = true
                continue
            }
            let field = part["text"] ?? part["content"]
            let text = field as? String
            // A string only needs more checks if both "type" and "refusal"
            // could appear alongside its own field.
            if inChoice, text == nil || part.count > 2 {
                let type = part["type"]
                let kind = metadata(type, tagged: tagged)
                if kind == "refusal", let refusal = metadata(part["refusal"], tagged: tagged),
                   !refusal.isEmpty { throw declined }
                // Other part types may carry arbitrary metadata in these fields.
                if text == nil, let field, !(field is NSNull), type == nil || kind == "text" {
                    throw unexpectedFinish
                }
            }
            guard let text, !hasNull else { continue }
            let fragment = ReplyText(text, tagged: tagged)
            if result == nil { result = fragment }
            else { result?.append(fragment) }
        }
        return hasNull ? nil : result
    }

    private static func parse(_ data: Data, recover: Bool = true) throws -> (NSDictionary, Bool)? {
        if data.count >= 16_384 { try Task.checkCancellation() }
        let tagged = recover ? try protectPrefixes(in: data) : nil
        if tagged != nil { try Task.checkCancellation() }
        guard let object = try? JSONSerialization.jsonObject(with: tagged ?? data) as? NSDictionary else { return nil }
        if data.count >= 16_384 { try Task.checkCancellation() }
        return (object, tagged != nil)
    }

    private static func protectPrefixes(in data: Data) throws -> Data? {
        try data.withUnsafeBytes { bytes -> Data? in
            // UTF-16 and UTF-32 JSON objects always have a zero in the first four bytes.
            guard bytes.count >= 4, let base = bytes.baseAddress, !bytes.prefix(4).contains(0) else { return nil }
            // Without a literal marker, only \u escapes can matter. Bound the
            // search for a candidate and fall back to scanning the entire input.
            if memchr(base, 0xef, bytes.count) == nil {
                guard let slash = memchr(base, 0x5c, bytes.count) else { return nil }
                var offset = base.distance(to: slash) + 1
                for _ in 0..<4 {
                    guard offset < bytes.count,
                          let u = memchr(base + offset, 0x75, bytes.count - offset) else { return nil }
                    let index = base.distance(to: u)
                    if bytes[index - 1] == 0x5c { break }
                    offset = index + 1
                }
            }
            var copied = 0
            var copy = Data()
            var sawMarker = false
            var nextCheck = 65_536
            let end = bytes.count - 4
            var start = 0
            // Scan nearby punctuation together and skip long spans between colons.
            while start < end {
                if start >= nextCheck {
                    try Task.checkCancellation()
                    nextCheck = start + 65_536
                }
                let stop = min(end, start + 64)
                // The next byte must be JSON whitespace or a quote.
                for colon in start..<stop where bytes[colon] == 0x3a && bytes[colon + 1] <= 0x22 {
                    guard let tag = prefix(in: bytes, after: colon) else { continue }
                    // Another value needs a comma after the closing quote
                    // and before the next key. Leave malformed input to Foundation.
                    guard copied == 0 || (colon - copied >= 4 &&
                        memchr(base + copied + 1, 0x2c, colon - copied - 3) != nil) else { return nil }
                    if copied == 0 { copy.reserveCapacity(bytes.count + 4) }
                    copy.append(contentsOf: bytes[copied..<tag.offset])
                    copy.append(0x21)
                    if tag.marker {
                        sawMarker = true
                        copy.append(contentsOf: [0xef, 0xbb, 0xbf])
                    }
                    copied = tag.offset
                }
                guard stop < end, let next = memchr(base + stop, 0x3a, end - stop) else { break }
                start = base.distance(to: next)
            }
            // A real ! may precede a marker in a different field. Without
            // any marker there is no need to copy the rest of the body.
            guard sawMarker else { return nil }
            copy.append(contentsOf: bytes[copied...])
            return copy
        }
    }

    // Only add complete string scalars. No quote, backslash, key, or structural
    // byte is replaced. Preserve the original leading scalar for Foundation.
    private static func prefix(in bytes: UnsafeRawBufferPointer, after colon: Int) -> (offset: Int, marker: Bool)? {
        var quote = colon + 1
        while quote < bytes.count, [9, 10, 13, 32].contains(bytes[quote]) { quote += 1 }
        // A quote inside a string would be escaped, never directly after the colon.
        guard quote + 3 < bytes.count, bytes[quote] == 0x22 else { return nil }
        let i = quote + 1
        if bytes[i] == 0xef, bytes[i + 1] == 0xbb, bytes[i + 2] == 0xbf { return (i + 3, true) }
        if bytes[i] == 0x21 { return (i, false) }
        guard i + 5 < bytes.count, bytes[i] == 0x5c, bytes[i + 1] == 0x75 else { return nil }
        // \u0021 is a literal !. Hexadecimal digits in \uFEFF may use either case.
        if bytes[(i + 2)...(i + 5)].elementsEqual("0021".utf8) { return (i, false) }
        guard bytes[i + 2] | 32 == 0x66, bytes[i + 3] | 32 == 0x65,
              bytes[i + 4] | 32 == 0x66, bytes[i + 5] | 32 == 0x66 else { return nil }
        return (i + 6, true)
    }

    private static let blank = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{feff}"))

    fileprivate static func hasReplyContent(_ text: String) -> Bool {
        // A provider can send a long run of spaces before its answer. Skip
        // ASCII whitespace in bulk and then test the same set as finalization.
        let skipped = text.utf8.withContiguousStorageIfAvailable { bytes in
            bytes.firstIndex { $0 != 0x20 && !(9...13).contains($0) } ?? bytes.count
        } ?? 0
        let start = text.utf8.index(text.startIndex, offsetBy: skipped)
        return text.unicodeScalars[start...].contains(where: isReplyContent)
    }

    static func isReplyContent(_ scalar: Unicode.Scalar) -> Bool {
        !blank.contains(scalar)
    }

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
            if let (object, tagged) = try parse(data, recover: recover),
               let text = object["transformed_text"] as? String {
                let transformed = ReplyText(text, tagged: tagged).value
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
