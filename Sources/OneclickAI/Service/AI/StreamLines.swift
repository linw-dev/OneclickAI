import Foundation

/// SSE recognizes LF, CR and CRLF. Unicode line separators inside JSON strings
/// are content. Bound an unterminated line before any conversion to String.
struct StreamLines {
    let maximumLine: Int
    let maximumBody: Int
    private var current = [UInt8]()
    private var count = 0
    private var afterCR = false

    init(maximumLine: Int = HTTPTransport.bodyLimit, maximumBody: Int = 2 * HTTPTransport.bodyLimit) {
        self.maximumLine = maximumLine
        self.maximumBody = maximumBody
    }

    mutating func receive(_ byte: UInt8) throws -> String? {
        guard count < maximumBody else { throw HTTPTransport.responseTooLarge }
        if count & 0x3fff == 0 { try Task.checkCancellation() }
        count += 1
        // CRLF is one line ending, never a blank line between two data fields.
        let pairedLF = afterCR && byte == 10
        afterCR = byte == 13
        if pairedLF { return nil }
        if byte == 10 || byte == 13 { return try flush() ?? "" }
        guard current.count < maximumLine else { throw HTTPTransport.responseTooLarge }
        current.append(byte)
        return nil
    }

    mutating func flush() throws -> String? {
        guard !current.isEmpty else { return nil }
        guard let line = String(bytes: current, encoding: .utf8) else { throw AIServiceError.invalidResponse }
        current.removeAll(keepingCapacity: true)
        return line
    }
}

/// Some providers send complete objects without blank lines. Decode those
/// immediately. If a data object fails to decode on its own, try it once
/// more at the event boundary to avoid reparsing after every field.
struct CompletionEvents {
    private var stream: CompletionStream
    private let maximumEvent: Int
    private var pending = ""

    init(structured: Bool, maximumEvent: Int) {
        stream = CompletionStream(structured: structured)
        self.maximumEvent = maximumEvent
    }

    mutating func receive(_ line: String, elapsed: Duration? = nil) throws -> CompletionStream.Event {
        if line.isEmpty { return pending.isEmpty ? .skip : try dispatch(elapsed: elapsed) }
        guard line.utf8.count <= maximumEvent else { throw HTTPTransport.responseTooLarge }
        if pending.isEmpty {
            do { return try stream.receive(line, elapsed: elapsed) }
            catch AIServiceError.invalidResponse {
                let field = line.drop(while: { $0.isWhitespace || $0 == "\u{feff}" })
                guard field.hasPrefix("data:"), field.dropFirst(5).drop(while: \.isWhitespace).first == "{" else {
                    throw AIServiceError.invalidResponse
                }
                pending = line
                return .skip
            }
        }
        let field = line.drop(while: { $0.isWhitespace || $0 == "\u{feff}" })
        // Error events still apply while comments, IDs and other fields do not.
        if field.hasPrefix("event:") { return try stream.receive(line, elapsed: elapsed) }
        guard field.hasPrefix("data:") || field == "data" else { return .skip }
        var value = field.dropFirst(5)
        if value.first == " " { value = value.dropFirst() }
        if value.utf8.count >= 6, value.trimmingCharacters(in: .whitespaces) == "[DONE]" {
            _ = try dispatch(elapsed: elapsed)
            return try stream.receive(line, elapsed: elapsed)
        }

        // SSE inserts one LF between data fields, including empty ones.
        guard value.utf8.count < maximumEvent - pending.utf8.count else { throw HTTPTransport.responseTooLarge }
        pending.append("\n")
        pending.append(contentsOf: value)
        return .skip
    }

    private mutating func dispatch(elapsed: Duration?) throws -> CompletionStream.Event {
        defer { pending = "" }
        return try stream.receive(pending, elapsed: elapsed)
    }

    mutating func finish() throws -> (text: String, raw: String) {
        if !pending.isEmpty { _ = try dispatch(elapsed: nil) }
        return try stream.finish()
    }
}
