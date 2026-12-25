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

/// Relocate UTF-16 positions only between a draft and the successful output
/// of the JSON formatter. It preserves token spelling, order, and whitespace
/// inside strings. Equal runs therefore stay aligned even inside a quoted value.
enum JSONSelection {
    static func formatted(_ ranges: [NSRange], from input: String, to output: String) -> [NSRange]? {
        var points = [(offset: Int, slot: Int, end: Bool)]()
        for (id, range) in ranges.enumerated() {
            guard range.location >= 0, range.length >= 0, range.location < Int.max - range.length else { return nil }
            points.append((range.location, 2 * id, false))
            points.append((NSMaxRange(range), 2 * id + 1, range.length > 0))
        }
        points.sort { $0.offset < $1.offset }
        var mapped = [Int](repeating: 0, count: points.count)
        var source = input.utf16.makeIterator(), result = output.utf16.makeIterator()
        var a = source.next(), b = result.next()
        var i = 0, j = 0, cursor = 0
        func space(_ unit: UInt16?) -> Bool {
            switch unit { case 9, 10, 13, 32: true; default: false }
        }
        while cursor < points.count {
            let left = i, right = j
            if i == 0, a == 0xfeff { a = source.next(); i += 1 }
            while space(a) { a = source.next(); i += 1 }
            while space(b) { b = result.next(); j += 1 }
            while cursor < points.count, points[cursor].offset <= i {
                let point = points[cursor]
                // Adjacent tokens can acquire indentation between them. Leave
                // a nonempty selection ending on the left token before it.
                if point.offset == i && !(point.end && left == i) {
                    mapped[point.slot] = j
                } else {
                    mapped[point.slot] = right + min(point.offset - left, j - right)
                }
                cursor += 1
            }
            guard cursor < points.count else { break }
            guard a != nil, a == b else { return nil }
            a = source.next()
            b = result.next()
            i += 1
            j += 1
        }
        return ranges.indices.map { index in
            let start = mapped[2 * index]
            return NSRange(location: start, length: mapped[2 * index + 1] - start)
        }
    }
}
