/// Scan borrowed UTF-8 without splitting a document into arrays of lines or words.
/// Only complete UTF-8 scalars are removed. Unicode line separators become LF
/// and CRLF counts as a single break.
enum TextLines {
    static func normalizeSpaces(_ input: String) throws -> String {
        var text = input
        text.makeContiguousUTF8()
        return try text.withUTF8 { [text] bytes in
            // Keep an already clean paste in its existing storage. When only a
            // suffix changes, copy the verified prefix once and resume there.
            let start = try unchangedPrefix(bytes)
            if start == bytes.count { return text }
            return try String(unsafeUninitializedCapacity: bytes.count) { output in
                if start > 0 {
                    _ = output.initialize(fromContentsOf: bytes[..<start])
                }
                return try normalizeSpaces(in: text, bytes: bytes, startingAt: start, into: output)
            }
        }
    }

    // Stop at the first uncertain space, including one followed by a non-ASCII
    // scalar that might belong to the same grapheme. No space is pending on return.
    private static func unchangedPrefix(_ bytes: UnsafeBufferPointer<UInt8>) throws -> Int {
        var cursor = 0, nextCheck = 0
        while cursor < bytes.count {
            if cursor >= nextCheck {
                try Task.checkCancellation()
                nextCheck = cursor + 16_384
            }
            let run = ordinaryPrefix(bytes, at: cursor, trim: true)
            cursor += run
            if run == 8 { continue }
            if bytes[cursor] == 32 {
                guard cursor > 0, bytes[cursor - 1] != 10, cursor + 1 < bytes.count,
                      (33...127).contains(bytes[cursor + 1]) else { return cursor }
            } else if bytes[cursor] != 10 && (lineBreak(bytes, at: cursor) != nil || space(bytes, at: cursor) != nil) {
                return cursor
            }
            cursor += 1
        }
        return cursor
    }

    private static func normalizeSpaces(
        in text: String, bytes: UnsafeBufferPointer<UInt8>, startingAt start: Int,
        into output: UnsafeMutableBufferPointer<UInt8>
    ) throws -> Int {
        var length = start
        func append(_ byte: UInt8) {
            output[length] = byte
            length += 1
        }

        var cursor = start
        var pendingSpace = false
        var hasWord = start > 0 && bytes[start - 1] != 10
        var nextCheck = 0
        while cursor < bytes.count {
            if cursor >= nextCheck {
                try Task.checkCancellation()
                nextCheck = cursor + 16_384
            }
            if bytes[cursor] > 32 {
                let run = ordinaryPrefix(bytes, at: cursor, trim: true)
                if run > 0 {
                    if pendingSpace { append(32); pendingSpace = false }
                    let next = cursor + run
                    let includesSpace = run < 8 && bytes[next] == 32 && next + 1 < bytes.count &&
                        (33...127).contains(bytes[next + 1])
                    let lengthToCopy = includesSpace ? run + 1 : run
                    _ = output[length...].initialize(fromContentsOf: bytes[cursor..<(cursor + lengthToCopy)])
                    hasWord = true
                    cursor += lengthToCopy
                    length += lengthToCopy
                    if run == 8 || includesSpace { continue }
                }
            }
            // Keep the final space for the normal grapheme check. A non-ASCII
            // predecessor may also need to keep the first space attached.
            if (bytes[cursor] == 32 || bytes[cursor] == 9) && (cursor == 0 || bytes[cursor - 1] < 128) {
                let end = min(nextCheck, bytes.count - 1)
                while cursor < end && (bytes[cursor + 1] == 32 || bytes[cursor + 1] == 9) { cursor += 1 }
            }
            let byte = bytes[cursor]
            if byte <= 32 || byte >= 128 {
                if let width = lineBreak(bytes, at: cursor) {
                    append(10)
                    pendingSpace = false
                    hasWord = false
                    cursor += width
                    continue
                }
                if let width = space(bytes, at: cursor) {
                    // Unicode Prepend marks can bind a space to the preceding
                    // grapheme. A space can itself carry marks or selectors.
                    let next = cursor + width
                    if byte != 9 && cursor > 0 && bytes[cursor - 1] >= 128 {
                        var previous = cursor - 1
                        while bytes[previous] & 0xc0 == 0x80 { previous -= 1 }
                        if mayAttachToSpace(bytes, at: previous) {
                            let index = text.utf8.index(text.startIndex, offsetBy: cursor)
                            if String.Index(index, within: text) == nil {
                                for i in cursor..<next { append(bytes[i]) }
                                cursor = next
                                continue
                            }
                        }
                    }
                    if byte != 9 && next < bytes.count && mayAttachToSpace(bytes, at: next) {
                        let index = text.utf8.index(text.startIndex, offsetBy: cursor)
                        cursor += text.utf8.distance(from: index, to: text.index(after: index))
                    } else {
                        cursor = next
                    }
                    pendingSpace = hasWord
                    continue
                }
            }
            if pendingSpace { append(32); pendingSpace = false }
            append(byte)
            hasWord = true
            cursor += 1
        }
        return length
    }

    // Skip grapheme lookups around ordinary Latin, punctuation, ideographs and
    // emoji. Leave join controls, skin tones and other scripts to Swift.
    private static func mayAttachToSpace(_ bytes: UnsafeBufferPointer<UInt8>, at i: Int) -> Bool {
        switch bytes[i] {
        case 0...0xcb, 0xe4...0xe9: return false   // U+0000…02FF and U+4000…9FFF
        case 0xe3: return bytes[i + 1] < 0x90       // U+3400…3FFF
        case 0xe2 where bytes[i + 1] == 0x80:       // U+2000…203F except ZWNJ and ZWJ
            return bytes[i + 2] == 0x8c || bytes[i + 2] == 0x8d
        case 0xf0 where bytes[i + 1] == 0x9f:       // U+1F000…1FAFF except skin tones
            return bytes[i + 2] > 0xab || (bytes[i + 2] == 0x8f && bytes[i + 3] >= 0xbb)
        default: return true
        }
    }

    static func unique(
        _ input: String,
        fingerprint: (Substring) -> UInt32 = { UInt32(truncatingIfNeeded: $0.hashValue) }
    ) throws -> String {
        var seen = LineIndex()
        var emitted = false
        return try lines(in: input, trim: false) { line, range, bytes, result in
            guard try seen.insert(line, key: fingerprint(line), range: range, bytes: bytes) else { return }
            if emitted { result.append("\n") }
            result.append(contentsOf: line)
            emitted = true
        }
    }

    // Common entries hold just a fingerprint and a UTF-8 offset into the
    // original text. Equal hashes never suffice to discard a line.
    private struct LineIndex {
        private var offsets = [UInt32: UInt32]()
        private var overflow = Set<Substring>()

        mutating func insert(
            _ line: Substring, key: UInt32, range: Range<Int>, bytes: UnsafeBufferPointer<UInt8>
        ) throws -> Bool {
            if let offset = offsets[key] {
                if offset == .max { return overflow.insert(line).inserted }
                let start = Int(offset)
                let end = start + range.count
                // The earlier occurrence has a line break after it. Check that
                // boundary before accepting an exact byte match.
                if end < bytes.count, lineBreak(bytes, at: end) != nil,
                   bytes[start..<end].elementsEqual(bytes[range]) { return false }

                // Equivalent spellings (é and e + ◌́) can have different lengths.
                // Recover the complete first line before comparing graphemes.
                var last = start
                while last < bytes.count && lineBreak(bytes, at: last) == nil {
                    if last.isMultiple(of: 16_384) { try Task.checkCancellation() }
                    last += 1
                }
                let source = line.base
                let lower = source.utf8.index(source.startIndex, offsetBy: start)
                let upper = source.utf8.index(source.startIndex, offsetBy: last)
                let first = source[lower..<upper]
                if first == line { return false }

                // A real collision. Promote the whole bucket so no later match
                // has to scan this first line again.
                offsets[key] = .max
                overflow.insert(first)
            } else if let offset = UInt32(exactly: range.lowerBound), offset != .max {
                offsets[key] = offset
                return true
            }
            // Also handles positions outside the compact offset range.
            return overflow.insert(line).inserted
        }
    }

    static func join(_ input: String) throws -> String {
        var paragraphBreak = false
        var continuingCJK = false
        return try lines(in: input, trim: true) { line, _, _, result in
            guard let first = line.unicodeScalars.first else {
                paragraphBreak = true
                return
            }
            if !result.isEmpty {
                if paragraphBreak {
                    result.append("\n\n")
                    continuingCJK = false
                } else if isListItem(line, first: first) {
                    result.append("\n")
                    continuingCJK = false
                } else if needsSeparator(after: result, before: line, first: first, continuingCJK: &continuingCJK) {
                    result.append(" ")
                }
            }
            result.append(contentsOf: line)
            paragraphBreak = false
        }
    }

    // Specialize the scan for each visitor so deduplication skips all trimming.
    @inline(__always)
    private static func lines(
        in input: String, trim: Bool,
        visit: (Substring, Range<Int>, UnsafeBufferPointer<UInt8>, inout String) throws -> Void
    ) throws -> String {
        // Force a contiguous representation once, including for NSString-backed input.
        var text = input
        text.makeContiguousUTF8()
        return try text.withUTF8 { [text] bytes in
            var result = ""
            result.reserveCapacity(bytes.count)
            var start = 0, end = 0, cursor = 0
            var nextCheck = 0
            func emit() throws {
                let lower = text.utf8.index(text.startIndex, offsetBy: start)
                let upper = text.utf8.index(lower, offsetBy: end - start)
                try visit(text[lower..<upper], start..<end, bytes, &result)
            }
            while cursor < bytes.count {
                if cursor >= nextCheck {
                    try Task.checkCancellation()
                    nextCheck = cursor + 16_384
                }
                let run = ordinaryPrefix(bytes, at: cursor, trim: trim)
                if run > 0 {
                    cursor += run
                    end = cursor
                    if run == 8 { continue }
                }
                if let width = lineBreak(bytes, at: cursor) {
                    try emit()
                    cursor += width
                    start = cursor
                    end = cursor
                } else if trim, let width = space(bytes, at: cursor, trimZeroWidthSpace: true) {
                    cursor += width
                    if start == end { start = cursor; end = cursor }
                } else {
                    cursor += 1
                    end = cursor
                }
            }
            // A single unchanged line needs neither hashing nor a second copy.
            if start == 0 && end == bytes.count { return text }
            try emit()
            return result
        }
    }

    // The buffer is valid UTF-8 borrowed from String. A leading byte guarantees
    // its continuation bytes exist. Match Swift's Character.isNewline.
    static func lineBreak(_ bytes: UnsafeBufferPointer<UInt8>, at i: Int) -> Int? {
        switch bytes[i] {
        case 10...12: return 1
        case 13: return i + 1 < bytes.count && bytes[i + 1] == 10 ? 2 : 1
        case 0xc2 where bytes[i + 1] == 0x85: return 2      // NEL
        case 0xe2 where bytes[i + 1] == 0x80 && (bytes[i + 2] == 0xa8 || bytes[i + 2] == 0xa9): return 3
        default: return nil
        }
    }

    // Skip up to eight ordinary bytes. Breaks can start with ASCII controls,
    // C2 or E2. Spaces also need 20, E1 and E3. Including E0 is harmless.
    // Subtraction marks bytes below the threshold and XOR turns matches into
    // zeros. A borrow can set later bits, so use only the first marked byte.
    private static func ordinaryPrefix(_ input: UnsafeBufferPointer<UInt8>, at i: Int, trim: Bool) -> Int {
        guard input.count - i >= 8, input[i] >= 14 else { return 0 }
        let raw = UnsafeRawBufferPointer(input).loadUnaligned(fromByteOffset: i, as: UInt64.self)
        let bytes = UInt64(littleEndian: raw)
        let ones: UInt64 = 0x0101_0101_0101_0101
        let c2 = bytes ^ (0xc2 * ones)
        let e2 = (bytes ^ (0xe2 * ones)) & (trim ? 0xfc * ones : .max)
        let low = (bytes &- (trim ? 33 : 14) * ones) & ~bytes
        let match = low | ((c2 &- ones) & ~c2) | ((e2 &- ones) & ~e2)
        return (match & 0x8080_8080_8080_8080).trailingZeroBitCount / 8
    }

    private static func space(
        _ bytes: UnsafeBufferPointer<UInt8>, at i: Int, trimZeroWidthSpace: Bool = false
    ) -> Int? {
        switch bytes[i] {
        case 9, 32: return 1
        case 0xc2 where bytes[i + 1] == 0xa0: return 2    // U+00A0
        case 0xe1 where bytes[i + 1] == 0x9a && bytes[i + 2] == 0x80: return 3
        case 0xe2:
            let middle = bytes[i + 1], end = bytes[i + 2]
            if middle == 0x80 && (end <= 0x8a || (trimZeroWidthSpace && end == 0x8b) || end == 0xaf) { return 3 }
            if middle == 0x81 && end == 0x9f { return 3 }
            return nil
        case 0xe3 where bytes[i + 1] == 0x80 && bytes[i + 2] == 0x80: return 3
        default: return nil
        }
    }

    private static func isListItem(_ line: Substring, first: Unicode.Scalar) -> Bool {
        switch first {
        case "-", "*", "•", "☐", "‣":
            return line.first == Character(first) && line.dropFirst().first == " "
        case "0"..."9": break
        default:
            guard !first.isASCII && first.properties.numericType != nil else { return false }
        }
        let rest = line.drop(while: \.isNumber)
        return rest.hasPrefix(". ") || rest.hasPrefix(") ") || rest.hasPrefix("、")
    }

    private static func needsSeparator(
        after result: String, before line: Substring, first: Unicode.Scalar, continuingCJK: inout Bool
    ) -> Bool {
        // If the line only extends the previous CJK grapheme, keep its known
        // base. Reading result.last on every line of marks would be quadratic.
        if !continuingCJK {
            switch first {
            case ".", ",", "!", "?", ";", ":", "\u{037e}": // Greek question mark normalizes to semicolon.
                if line.first == Character(first) { return false }
            default:
                if !first.isASCII && isCJK(first.value) { return false }
            }
            guard let last = result.last else { return false }
            if last.isASCII { return last != "-" && last != "/" }
            guard let scalar = last.unicodeScalars.first, isCJK(scalar.value) else { return last != "—" }
        }
        // Ask Swift's segmenter if every scalar joins an ordinary base. This
        // includes spacing marks and follows platform-specific Unicode tables.
        continuingCJK = !first.isASCII && line.unicodeScalars.allSatisfy {
            ("a" + String($0)).count == 1 && !Task.isCancelled
        }
        return false
    }

    private static func isCJK(_ code: UInt32) -> Bool {
        switch code {
        case 0x2E80...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0xFF00...0xFFEF, 0x20000...0x323AF: return true
        default: return false
        }
    }
}
