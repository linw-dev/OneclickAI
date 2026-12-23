import Foundation

/// SSE recognizes LF, CR and CRLF. Unicode line separators inside JSON strings
/// are content. Bound an unterminated line before any conversion to String.
struct StreamLines {
    let maximumLine: Int
    let maximumBody: Int
    private var current = [UInt8]()
    private var count = 0

    init(maximumLine: Int = HTTPTransport.bodyLimit, maximumBody: Int = 2 * HTTPTransport.bodyLimit) {
        self.maximumLine = maximumLine
        self.maximumBody = maximumBody
    }

    mutating func receive(_ byte: UInt8) throws -> String? {
        guard count < maximumBody else { throw HTTPTransport.responseTooLarge }
        if count & 0x3fff == 0 { try Task.checkCancellation() }
        count += 1
        if byte == 10 || byte == 13 { return try flush() }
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
