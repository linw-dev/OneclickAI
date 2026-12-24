/// A position in user text, without storing any of the text in an error or log.
public struct JSONIssue: Error, Equatable, Sendable, CustomStringConvertible {
    public enum Reason: String, Sendable {
        case value = "Expected a JSON value"
        case key = "Expected a quoted property name"
        case colon = "Expected a colon after the property name"
        case separator = "Expected a comma or matching closing bracket"
        case trailingComma = "Remove the trailing comma"
        case trailingInput = "Unexpected text after the JSON value"
        case string = "Unterminated string or unescaped control character"
        case escape = "Invalid string escape or Unicode surrogate pair"
        case number = "Invalid number"
        case depth = "JSON nesting exceeds 512 levels"
        case expansion = "Formatting would add more than 64 MiB of whitespace"
    }

    public let reason: Reason
    /// One-based line and grapheme column in the input.
    public let line: Int
    public let column: Int
    /// Zero-based UTF-8 byte offset in the original input, or its byte count at EOF.
    public let utf8Offset: Int
    /// Zero-based UTF-16 code unit offset for editors and Foundation ranges.
    public let utf16Offset: Int

    public var description: String { "\(reason.rawValue) (line \(line), column \(column))" }
}

/// A nonrecursive JSON token formatter. It validates separators, numbers and
/// escaped strings without creating an object graph or converting any numbers.
/// Duplicate keys, order and even the original escape spelling survive intact.
enum JSONFormatter {
    static func format(_ text: String) throws -> String {
        // Keep an immutable view for grapheme columns while the parser borrows
        // UTF-8. Neither the parser nor its input buffer escapes this closure.
        var storage = text
        storage.makeContiguousUTF8()
        return try storage.withUTF8 { [storage] input in
            var parser = Parser(input: input, source: storage)
            return try parser.format()
        }
    }

    private struct Parser {
        enum State { case value, firstElement, firstKey, key, colon, separator }

        let input: UnsafeBufferPointer<UInt8>
        let source: String
        var output = [UInt8]()
        var closers = [UInt8]()
        var cursor = 0
        var nextCheck = 0
        var addedWhitespace = 0

        mutating func format() throws -> String {
            output.reserveCapacity(input.count)
            // RFC 8259 permits parsers to ignore a single leading UTF-8 BOM.
            if input.starts(with: [0xef, 0xbb, 0xbf]) { cursor = 3 }
            var state = State.value
            while true {
                try checkCancellation()
                whitespace: while cursor < input.count {
                    switch input[cursor] {
                    case 9, 10, 13, 32:
                        cursor += 1
                        try checkCancellation()
                    default: break whitespace
                    }
                }
                let byte: UInt8? = cursor < input.count ? input[cursor] : nil
                switch state {
                case .firstElement, .firstKey:
                    if byte == closers.last {
                        output.append(closers.removeLast())
                        cursor += 1
                        state = .separator
                    } else {
                        try indent()
                        state = state == .firstElement ? .value : .key
                    }
                case .key:
                    guard byte == 34 else { throw issue(byte == 125 ? .trailingComma : .key) }
                    try quotedString()
                    state = .colon
                case .colon:
                    guard byte == 58 else { throw issue(.colon) }
                    output.append(58)
                    output.append(32)
                    addedWhitespace += 1
                    cursor += 1
                    state = .value
                case .value:
                    guard let byte else { throw issue(.value) }
                    switch byte {
                    case 123, 91: // { [
                        guard closers.count < 512 else { throw issue(.depth) }
                        output.append(byte)
                        closers.append(byte == 123 ? 125 : 93)
                        cursor += 1
                        state = byte == 123 ? .firstKey : .firstElement
                        continue
                    case 34: try quotedString()
                    case 45, 48...57: try number()
                    case 116: try literal([116, 114, 117, 101])      // true
                    case 102: try literal([102, 97, 108, 115, 101]) // false
                    case 110: try literal([110, 117, 108, 108])     // null
                    case 93 where closers.last == 93: throw issue(.trailingComma)
                    default: throw issue(.value)
                    }
                    state = .separator
                case .separator:
                    guard let end = closers.last else {
                        guard byte == nil else { throw issue(.trailingInput) }
                        return String(decoding: output, as: UTF8.self)
                    }
                    if byte == end {
                        closers.removeLast()
                        try indent()
                        output.append(end)
                        cursor += 1
                    } else if byte == 44 {
                        output.append(44)
                        cursor += 1
                        try indent()
                        state = end == 125 ? .key : .value
                    } else {
                        throw issue(.separator)
                    }
                }
            }
        }

        mutating func checkCancellation() throws {
            if cursor >= nextCheck {
                try Task.checkCancellation()
                nextCheck = cursor + 16_384
            }
        }

        mutating func indent() throws {
            let count = closers.count * 2
            addedWhitespace += count + 1
            guard addedWhitespace <= 64 * 1_024 * 1_024 else { throw issue(.expansion) }
            output.append(10)
            output.append(contentsOf: repeatElement(32, count: count))
        }

        mutating func literal(_ bytes: [UInt8]) throws {
            guard input[cursor...].starts(with: bytes) else { throw issue(.value) }
            output.append(contentsOf: bytes)
            cursor += bytes.count
        }

        mutating func number() throws {
            let start = cursor
            _ = consume(45)
            if consume(48) {
                if cursor < input.count && isDigit(input[cursor]) { throw issue(.number) }
            } else {
                try digits()
            }
            if consume(46) { try digits() }
            if consume(101) || consume(69) {
                if !consume(43) { _ = consume(45) }
                try digits()
            }
            output.append(contentsOf: input[start..<cursor])
        }

        func isDigit(_ byte: UInt8) -> Bool { byte >= 48 && byte <= 57 }

        mutating func digits() throws {
            let start = cursor
            while cursor < input.count && isDigit(input[cursor]) {
                cursor += 1
                try checkCancellation()
            }
            guard cursor > start else { throw issue(.number) }
        }

        mutating func consume(_ byte: UInt8) -> Bool {
            guard cursor < input.count && input[cursor] == byte else { return false }
            cursor += 1
            return true
        }

        mutating func quotedString() throws {
            let start = cursor
            cursor += 1
            while cursor < input.count {
                try checkCancellation()
                let byte = input[cursor]
                if byte == 34 {
                    cursor += 1
                    output.append(contentsOf: input[start..<cursor])
                    return
                }
                if byte < 32 { throw issue(.string) }
                cursor += 1
                if byte == 92 { try escape() }
            }
            throw issue(.string)
        }

        mutating func escape() throws {
            guard cursor < input.count else { throw issue(.escape) }
            switch input[cursor] {
            case 34, 47, 92, 98, 102, 110, 114, 116: cursor += 1
            case 117:
                cursor += 1
                let code = try hexQuad()
                if (0xd800...0xdbff).contains(code) {
                    guard consume(92), consume(117), (0xdc00...0xdfff).contains(try hexQuad()) else {
                        throw issue(.escape)
                    }
                } else if (0xdc00...0xdfff).contains(code) {
                    throw issue(.escape)
                }
            default: throw issue(.escape)
            }
        }

        mutating func hexQuad() throws -> Int {
            var value = 0
            for _ in 0..<4 {
                guard cursor < input.count else { throw issue(.escape) }
                let digit = input[cursor]
                value *= 16
                switch digit {
                case 48...57: value += Int(digit) - 48
                case 65...70: value += Int(digit) - 55
                case 97...102: value += Int(digit) - 87
                default: throw issue(.escape)
                }
                cursor += 1
            }
            return value
        }

        func issue(_ reason: JSONIssue.Reason) -> any Error {
            // Only the final line needs grapheme indexing. Counting earlier
            // breaks in place avoids allocating and traversing a second String.
            let prefix = UnsafeBufferPointer(rebasing: input[..<cursor])
            var line = 1, start = 0, offset = 0
            var nextCheck = 0
            var onlyASCII = true
            var utf16Offset = cursor
            while offset < cursor {
                if offset >= nextCheck {
                    if Task.isCancelled { return CancellationError() }
                    nextCheck = offset + 16_384
                }
                if let width = TextLines.lineBreak(prefix, at: offset) {
                    // CRLF occupies two UTF-16 units. Unicode line separators use one.
                    if input[offset] >= 128 { utf16Offset -= width - 1 }
                    line += 1
                    offset += width
                    start = offset
                    onlyASCII = true
                } else if input[offset] < 128 {
                    offset += 1
                } else {
                    // Two-byte scalars save one code unit. Both three- and
                    // four-byte scalars save two, including surrogate pairs.
                    let first = input[offset]
                    utf16Offset -= first < 0xe0 ? 1 : 2
                    offset += first < 0xe0 ? 2 : (first < 0xf0 ? 3 : 4)
                    onlyASCII = false
                }
            }
            var column = cursor - start + 1
            if !onlyASCII {
                let lower = source.utf8.index(source.startIndex, offsetBy: start)
                let upper = source.utf8.index(lower, offsetBy: cursor - start)
                let finalLine = source[lower..<upper]
                var position = finalLine.startIndex
                column = 1
                while position < finalLine.endIndex {
                    finalLine.formIndex(after: &position)
                    column += 1
                    if column.isMultiple(of: 4096), Task.isCancelled { return CancellationError() }
                }
            }
            if Task.isCancelled { return CancellationError() }
            return JSONIssue(reason: reason, line: line, column: column,
                             utf8Offset: cursor, utf16Offset: utf16Offset)
        }
    }
}
