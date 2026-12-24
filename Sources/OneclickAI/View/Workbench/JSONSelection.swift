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
