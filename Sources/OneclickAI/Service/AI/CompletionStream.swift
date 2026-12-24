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
    private(set) var accumulated = ""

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
        guard let delta = event.content, !delta.isEmpty else { return .skip }

        accumulated += delta
        if structured { structuredText.append(delta) }
        let time = elapsed ?? start.duration(to: .now)
        if let lastPreview, time - lastPreview < .milliseconds(33) { return .skip }
        // An envelope or a partial escape has no visible frame to throttle.
        let preview = structured ? structuredText.snapshot() : accumulated
        guard let preview else { return .skip }
        lastPreview = time
        return .preview(preview)
    }

    func finish() throws -> (text: String, raw: String) {
        if plainResponse.isEmpty && !receivedCompletion {
            throw CompletionDecoder.incompleteStream
        }
        let raw = plainResponse.isEmpty ? accumulated : try CompletionDecoder.content(in: Data(plainResponse.utf8)) ?? ""
        return try CompletionDecoder.finalize(raw, structured: structured)
    }
}

enum CompletionDecoder {
    static var providerError: AIServiceError {
        .message(tr("供应商返回错误，请检查模型与鉴权配置。"))
    }

    static var incompleteStream: AIServiceError {
        .message(tr("流式响应提前结束，未写回不完整的内容。请重试或关闭流式输出。"))
    }

    static func content(in data: Data) throws -> String? {
        try decode(data, standalone: true).content
    }

    static func decode(_ data: Data, standalone: Bool = false) throws -> (content: String?, finished: Bool) {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIServiceError.invalidResponse
        }
        if let error = object["error"], !(error is NSNull) {
            throw CompletionDecoder.providerError
        }
        var finished = false
        if let choices = object["choices"] as? [[String: Any]], !choices.isEmpty {
            // A stream can interleave alternatives, even one per event. Only
            // choice zero can contribute text or finish the selected reply.
            // Older providers omit indices and put their first choice first.
            let primary = choices.first { $0["index"] as? Int == 0 }
            guard let choice = primary ?? (choices.allSatisfy { $0["index"] == nil } ? choices.first : nil) else {
                return (nil, false)
            }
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
                    if let text = string(from: message["content"]) { return (text, finished) }
                }
            }
            if let text = choice["text"] as? String { return (text, finished) }
        }
        return (object["output_text"] as? String ?? string(from: object["content"]), finished)
    }

    private static func string(from content: Any?) -> String? {
        if let text = content as? String { return text }
        guard let parts = content as? [[String: Any]] else { return nil }
        let fragments = parts.compactMap { ($0["text"] ?? $0["content"]) as? String }
        return fragments.isEmpty ? nil : fragments.joined()
    }

    static func finalize(_ raw: String, structured: Bool = false) throws -> (text: String, raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AIServiceError.emptyResponse }
        var candidate = text[...]
        if text.hasSuffix("```"), let newline = text.firstIndex(where: \.isNewline),
           ["```json", "```"].contains(text[..<newline].lowercased()) {
            candidate = text[text.index(after: newline)...].dropLast(3)
        }
        if candidate.drop(while: \.isWhitespace).first == "{",
           let object = try? JSONSerialization.jsonObject(with: Data(candidate.utf8)) as? [String: Any],
           let transformed = object["transformed_text"] as? String {
            let value = transformed.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { throw AIServiceError.emptyResponse }
            return (transformed, raw)
        }
        if structured {
            throw AIServiceError.message(tr("供应商没有返回完整的 transformed_text 字段。请检查模型，或关闭 Structured Output 后重试。"))
        }
        // Fences and indentation in ordinary Markdown/code are user content.
        return (raw, raw)
    }
}
