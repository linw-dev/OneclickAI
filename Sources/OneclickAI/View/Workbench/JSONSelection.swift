import Foundation
import OneclickCore

extension JSONIssue {
    /// Jump to the parser's byte offset instead of walking the whole document
    /// again. Convert just the affected span into TextKit's UTF-16 coordinates.
    func selection(in text: String) async -> NSRange? {
        let bytes = text.utf8
        guard !Task.isCancelled,
              let cursor = bytes.index(bytes.startIndex, offsetBy: utf8Offset, limitedBy: bytes.endIndex)
        else { return nil }
        if cursor == bytes.endIndex { return NSRange(location: utf16Offset, length: 0) }
        // For a trailing comma the parser points at the closing bracket.
        // Only JSON's four ASCII whitespace bytes may intervene.
        if reason == .trailingComma {
            guard bytes[cursor] == 93 || bytes[cursor] == 125 else { return nil }
            var position = cursor
            var remaining = 16_384
            while position > bytes.startIndex {
                let previous = bytes.index(before: position)
                switch bytes[previous] {
                case 9, 10, 13, 32: position = previous
                case 44:
                    let distance = bytes.distance(from: previous, to: cursor)
                    guard distance <= utf16Offset else { return nil }
                    return NSRange(location: utf16Offset - distance, length: 1)
                default: return nil
                }
                remaining -= 1
                if remaining == 0 {
                    if Task.isCancelled { return nil }
                    remaining = 16_384
                }
            }
            return nil
        }
        guard let start = String.Index(cursor, within: text) else {
            // A combining mark immediately after a quote can be the first
            // invalid scalar. Reveal its cluster, not an unrelated next word.
            guard cursor.samePosition(in: text.unicodeScalars) != nil else { return nil }
            return (text as NSString).rangeOfComposedCharacterSequence(at: cursor.utf16Offset(in: text))
        }
        var end = text.index(after: start)
        if reason == .value, text[start].isLetter {
            while end < text.endIndex {
                let c = text[end]
                guard c.isLetter || c.isNumber || c == "_" else { break }
                if Task.isCancelled { return nil }
                text.formIndex(after: &end)
            }
        }
        return NSRange(location: utf16Offset, length: text[start..<end].utf16.count)
    }
}

/// Map editor selections only to the successful result of formatting this
/// input. Spelling, order and whitespace inside quoted strings are unchanged.
enum JSONSelection {
    private typealias Point = (offset: Int, slot: Int, end: Bool)
    private typealias Bytes = UnsafeBufferPointer<UInt8>

    static func formatted(_ ranges: [NSRange], from input: String, to output: String) -> [NSRange]? {
        var points = [Point]()
        for (id, range) in ranges.enumerated() {
            guard range.location >= 0, range.length >= 0, range.location < Int.max - range.length else { return nil }
            points.append((range.location, 2 * id, false))
            points.append((NSMaxRange(range), 2 * id + 1, range.length > 0))
        }
        points.sort { $0.offset < $1.offset }
        var source = input, result = output
        return source.withUTF8 { a in result.withUTF8 { b in map(points, from: a, to: b) } }
    }

    private static func map(_ points: [Point], from a: Bytes, to b: Bytes) -> [NSRange]? {
        var mapped = [Int](repeating: 0, count: points.count)
        var i = 0, j = 0, units = 0, delta = 0, cursor = 0
        func space(_ byte: UInt8) -> Bool {
            switch byte { case 9, 10, 13, 32: true; default: false }
        }
        while cursor < points.count {
            let left = units, right = units + delta
            if i == 0, a.starts(with: [0xef, 0xbb, 0xbf]) { i += 3; units += 1 }
            while i < a.count, space(a[i]) { i += 1; units += 1 }
            let gap = j
            if i < a.count, j < b.count, b[j] == 10, let base = b.baseAddress {
                // Only indentation can intervene between an inserted newline
                // and the next token. Skip even deeply indented runs in bulk.
                guard let next = memchr(base + j, Int32(a[i]), b.count - j) else { return nil }
                j = UnsafeRawPointer(base).distance(to: next)
            } else {
                while j < b.count, space(b[j]) { j += 1 }
            }
            let indent = j - gap
            delta += indent - (units - left)
            while cursor < points.count, points[cursor].offset <= units {
                let point = points[cursor]
                // A selection ending just before an inserted newline stays
                // on the left. The next token and its caret move right.
                if point.offset == units && !(point.end && left == units) {
                    mapped[point.slot] = units + delta
                } else {
                    mapped[point.slot] = right + min(point.offset - left, indent)
                }
                cursor += 1
            }
            if cursor == points.count { break }

            // Walk unchanged text once, in UTF-16 editor coordinates. Reject
            // a proposed endpoint between the two halves of a surrogate pair.
            let target = points[cursor].offset
            repeat {
                guard i < a.count, j < b.count, a[i] == b[j] else { return nil }
                let byte = a[i]
                let width = byte < 128 ? 1 : byte < 224 ? 2 : byte < 240 ? 3 : 4
                units += width == 4 ? 2 : 1
                i += width
                j += width
            } while units < target && i < a.count && j < b.count && !space(a[i]) && !space(b[j])
            guard units <= target else { return nil }
        }
        return (0..<(points.count / 2)).map { index in
            let start = mapped[2 * index]
            return NSRange(location: start, length: mapped[2 * index + 1] - start)
        }
    }
}
