#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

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
                    let start = cursor
                    try quotedString()
                    output.append(contentsOf: input[start..<cursor])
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
                    let start = cursor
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
                    // A root scalar without any surrounding whitespace is
                    // already formatted. Keep its original bytes.
                    if start == 0, cursor == input.count { return source }
                    output.append(contentsOf: input[start..<cursor])
                    state = .separator
                case .separator:
                    guard let end = closers.last else {
                        guard byte == nil else { throw issue(.trailingInput) }
                        return formattedText()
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

        private func formattedText() -> String {
            #if canImport(Darwin) || canImport(Glibc)
            // An already formatted document can keep the original String.
            // Compare whole bytes (including embedded escapes), never
            // character equality. Tiny outputs are cheap to decode.
            if input.count >= 256, output.count == input.count, let original = input.baseAddress {
                let unchanged = output.withUnsafeBufferPointer { bytes in
                    guard let formatted = bytes.baseAddress else { return false }
                    return memcmp(formatted, original, input.count) == 0
                }
                if unchanged { return source }
            }
            #endif
            return String(decoding: output, as: UTF8.self)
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
            cursor += bytes.count
        }

        mutating func number() throws {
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
            cursor += 1
            let minimumSpan = 20
            var runStart = cursor
            var previousRun = minimumSpan
            // Match a quote, a backslash or an unescaped C0 byte.
            // Subtraction can flag later lanes after an earlier hit.
            // Read in byte order and trust only the first marked lane.
            while input.count - cursor >= 8 {
                let raw = UnsafeRawBufferPointer(input).loadUnaligned(fromByteOffset: cursor, as: UInt64.self)
                let bytes = UInt64(littleEndian: raw)
                let ones: UInt64 = 0x0101_0101_0101_0101
                let quote = bytes ^ (34 * ones)
                let slash = bytes ^ (92 * ones)
                let low = (bytes &- 32 * ones) & ~bytes
                let hits = low | ((quote &- ones) & ~quote) | ((slash &- ones) & ~slash)
                let special = hits & 0x8080_8080_8080_8080
                if special != 0 {
                    cursor += special.trailingZeroBitCount / 8
                    if input[cursor] == 34 {
                        cursor += 1
                        return
                    }
                    // Resume word scanning after short escape groups such as \r\n.
                    // Two nearby runs with little plain text, or a word starting
                    // with dense escapes, are cheaper in the byte loop below.
                    // Extra marked lanes can only select that fallback.
                    let run = cursor - runStart
                    guard run + previousRun >= minimumSpan, input[cursor] == 92,
                          run != 0 || special.nonzeroBitCount < 4 else { break }
                    previousRun = run
                    let end = min(input.count, cursor + 16)
                    repeat {
                        cursor += 1
                        try escape()
                        try checkCancellation()
                    } while cursor < end && input[cursor] == 92
                    runStart = cursor
                    continue
                }
                cursor += 8
                try checkCancellation()
            }
            while cursor < input.count {
                try checkCancellation()
                let byte = input[cursor]
                if byte == 34 {
                    cursor += 1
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
            var line = 1, offset = 0, utf16Offset = cursor
            var lastBreak = -1, lastHigh = -1
            let raw = UnsafeRawBufferPointer(prefix)
            let ones: UInt64 = 0x0101_0101_0101_0101
            let top: UInt64 = 0x8080_8080_8080_8080
            // Set the top bit of each zero byte. Unlike the string
            // scanner we count *all* matches, so avoid cross-byte borrows.
            func zeroBytes(_ x: UInt64) -> UInt64 {
                let low: UInt64 = 0x7f7f_7f7f_7f7f_7f7f
                return ~(((x & low) &+ low) | x | low)
            }
            while cursor - offset >= 10 {
                if offset.isMultiple(of: 16_384), Task.isCancelled { return CancellationError() }
                // Count eight bytes and look ahead two more for CRLF, NEL,
                // U+2028 and U+2029. Count a CRLF at its LF only.
                let a = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self))
                // ASCII above CR cannot start a newline or change the
                // UTF-16 length. Unaligned loads stay within the prefix.
                if (a | (a &- 14 * ones)) & top == 0 {
                    offset += 8
                    continue
                }
                let b = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: offset + 1, as: UInt64.self))
                let c = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: offset + 2, as: UInt64.self))
                let even = a & ~ones
                let ascii = zeroBytes(even ^ (10 * ones)) | zeroBytes(even ^ (12 * ones))
                let crlf = zeroBytes((a ^ (13 * ones)) | (b ^ (10 * ones)))
                let nel = zeroBytes((a ^ (0xc2 * ones)) | (b ^ (0x85 * ones)))
                let ls = zeroBytes((a ^ (0xe2 * ones)) | (b ^ (0x80 * ones)) | ((c | ones) ^ (0xa9 * ones)))
                let breaks = (ascii & ~crlf) | nel | ls
                if breaks != 0 {
                    line += breaks.nonzeroBitCount
                    lastBreak = offset + 7 - breaks.leadingZeroBitCount / 8
                }
                let high = a & top
                if high != 0 {
                    lastHigh = offset + 7 - high.leadingZeroBitCount / 8
                    // Every leading byte starts one UTF-16 unit, or two
                    // for a four-byte scalar. A block can end mid-scalar.
                    utf16Offset -= (high & ~(a << 1)).nonzeroBitCount
                    utf16Offset += (high & (a << 1) & (a << 2) & (a << 3)).nonzeroBitCount
                }
                offset += 8
            }
            for i in offset..<cursor {
                let byte = prefix[i]
                if byte >= 128 { lastHigh = i }
                if byte & 0xc0 == 0x80 { utf16Offset -= 1 }
                if byte >= 0xf0 { utf16Offset += 1 }
                if let width = TextLines.lineBreak(prefix, at: i), byte != 13 || width == 1 {
                    line += 1
                    lastBreak = i
                }
            }
            let start = lastBreak < 0 ? 0 : lastBreak + (TextLines.lineBreak(prefix, at: lastBreak) ?? 1)
            var column = cursor - start + 1
            if lastHigh >= start {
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
