import Foundation

/// Byte-exact comparisons for TextKit updates. Swift String equality considers
/// canonically equivalent Unicode sequences equal even when their UTF-16 ranges
/// differ. Avoid re-enumerating a long, unchanged draft for every UI refresh.
enum WorkbenchText {
    /// TextKit can hand us a fragmented NSString. A direct UTF-8 traversal
    /// may ask it for each UTF-16 unit separately on every redraw. Take one
    /// bulk snapshot before sharing the edit with SwiftUI and background work.
    static func snapshot(_ text: String) -> String {
        guard !text.isContiguousUTF8 else { return text }
        let source = text as NSString
        let range = NSRange(location: 0, length: source.length)
        return withUnsafeTemporaryAllocation(of: UInt16.self, capacity: range.length) { buffer in
            guard let base = buffer.baseAddress else { return "" }
            source.getCharacters(base, range: range)
            return String(decoding: buffer, as: UTF16.self)
        }
    }

    static func equal(_ left: String, _ right: String) -> Bool {
        left.utf8.count == right.utf8.count && hasPrefix(left, prefix: right)
    }

    static func hasPrefix(_ text: String, prefix: String) -> Bool {
        guard !prefix.isEmpty else { return true }
        var source = text
        var expected = prefix
        return source.withUTF8 { bytes in
            expected.withUTF8 { leading in
                guard leading.count <= bytes.count,
                      let start = bytes.baseAddress, let other = leading.baseAddress else { return false }
                return start == other || memcmp(start, other, leading.count) == 0
            }
        }
    }

    /// Keep the byte offset and count before the last grapheme, which can
    /// grow on the next update. The counter never holds a copy of the draft.
    struct StreamCount {
        private var prefixBytes = 0
        private var prefixCount = 0

        mutating func update(_ text: String, after previous: String) -> Int? {
            guard text.utf8.count <= 8_192 else {
                self = StreamCount()
                return nil
            }
            let count: Int
            var last: String.Index
            if prefixBytes > 0, prefixBytes < previous.utf8.count,
               WorkbenchText.hasPrefix(text, prefix: previous),
               var cursor = String.Index(text.utf8.index(text.startIndex, offsetBy: prefixBytes), within: text) {
                var total = prefixCount
                repeat {
                    last = cursor
                    text.formIndex(after: &cursor)
                    total += 1
                } while cursor < text.endIndex
                count = total
            } else {
                // A revised snapshot can change any earlier boundary.
                count = text.count
                guard count > 1 else {
                    self = StreamCount()
                    return count
                }
                last = text.index(before: text.endIndex)
            }
            prefixBytes = text.utf8.distance(from: text.startIndex, to: last)
            prefixCount = count - 1
            return count
        }
    }

    /// Match Character.isNewline without segmenting every word into graphemes.
    /// Newline scalars are separate graphemes except for the CRLF pair.
    static func lineCount(_ text: String) -> Int {
        var lines = 1
        var previous: UInt32 = 0
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 10 where previous != 13: lines += 1
            case 11...13, 0x85, 0x2028, 0x2029: lines += 1
            default: break
            }
            previous = scalar.value
        }
        return lines
    }

    /// Use the already counted lines on ASCII drafts. For other scripts
    /// the summary only needs a line scan if the text actually changed.
    struct Counts {
        let characters: Int
        let lines: Int?
    }

    static func previewCounts(_ text: String) throws -> Counts {
        try Task.checkCancellation()
        var source = text
        if let counts = try source.withUTF8(asciiCounts) { return counts }

        let bytes = source.utf8
        var characters = 0, start = source.startIndex
        while let target = bytes.index(start, offsetBy: 65_536, limitedBy: bytes.endIndex), target < bytes.endIndex {
            try Task.checkCancellation()
            // Between ASCII bytes or after a newline, only CRLF can
            // cross a boundary. Otherwise advance by whole characters.
            var end = target
            let limit = bytes.index(target, offsetBy: 512, limitedBy: bytes.endIndex) ?? bytes.endIndex
            while end < limit {
                let previous = bytes[bytes.index(before: end)], next = bytes[end]
                if (10...13).contains(previous) || (previous < 128 && next < 128) {
                    if previous == 13 && next == 10 { bytes.formIndex(after: &end) }
                    characters += source.distance(from: start, to: end)
                    start = end
                    break
                }
                bytes.formIndex(after: &end)
            }
            // With no nearby boundary, still stop at the next checkpoint.
            while start < target {
                source.formIndex(after: &start)
                characters += 1
            }
        }
        characters += source.distance(from: start, to: source.endIndex)
        try Task.checkCancellation()
        return Counts(characters: characters, lines: nil)
    }

    // In ASCII every byte is one character except CRLF. Count both
    // measures together and check for cancellation between blocks.
    private static func asciiCounts(_ bytes: UnsafeBufferPointer<UInt8>) throws -> Counts? {
        guard let last = bytes.last else { return Counts(characters: 0, lines: 1) }
        guard last < 128 else { return nil }
        var offset = 0, pairs = 0
        var breaks = (10...13).contains(last) ? 1 : 0
        while offset < bytes.count - 1 {
            try Task.checkCancellation()
            let end = min(offset + 16_384, bytes.count - 1)
            var combined: UInt8 = 0
            for i in offset..<end {
                let byte = bytes[i], next = bytes[i + 1]
                combined |= byte
                // Both totals are bounded by the byte count.
                breaks &+= (10...13).contains(byte) ? 1 : 0
                pairs &+= byte == 13 && next == 10 ? 1 : 0
            }
            if combined >= 128 { return nil }
            offset = end
        }
        return Counts(characters: bytes.count - pairs, lines: 1 + breaks - pairs)
    }
}
