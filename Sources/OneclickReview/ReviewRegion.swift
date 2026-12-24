import Foundation
#if canImport(Glibc)
import Glibc
#endif

/// Skip byte-identical edges before tokenizing a long draft. Leave whole
/// whitespace runs inside the comparison so indentation and line endings
/// retain their exact ranges. Ambiguous boundaries fall back to full text.
enum ReviewRegion {
    /// nil means the two drafts match, including their Unicode spelling.
    static func changed(_ original: String, _ revision: String) -> (Substring, Substring)? {
        var a = original, b = revision
        let edges = a.withUTF8 { left in b.withUTF8 { right in sharedEdges(left, right) } }
        guard let edges else { return nil }
        func region(_ text: String) -> Substring? {
            var start = text.startIndex, end = text.endIndex
            if edges.head > 0 {
                let offset = text.utf8.index(start, offsetBy: edges.head)
                guard let index = boundary(offset, in: text, leading: true) else { return nil }
                start = index
            }
            if edges.tail > 0 {
                let offset = text.utf8.index(end, offsetBy: -edges.tail)
                guard let index = boundary(offset, in: text, leading: false) else { return nil }
                end = index
            }
            return text[start..<end]
        }
        guard let before = region(original), let after = region(revision) else {
            return (original[...], revision[...])
        }
        return (before, after)
    }

    /// Check each spelling separately. A byte can be part of a larger
    /// grapheme such as CRLF or a space with a combining character.
    private static func boundary(_ offset: String.Index, in text: String, leading: Bool) -> String.Index? {
        guard let index = String.Index(offset, within: text), let previous = text[..<index].last else { return nil }
        let next = text[index]
        if previous.isWhitespace != leading && next.isWhitespace == leading { return index }
        func ideograph(_ character: Character) -> Bool {
            guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else { return false }
            return (0x4000...0x9fff).contains(scalar.value)
        }
        return ideograph(previous) && ideograph(next) ? index : nil
    }

    private static func sharedEdges(
        _ left: UnsafeBufferPointer<UInt8>, _ right: UnsafeBufferPointer<UInt8>
    ) -> (head: Int, tail: Int)? {
        guard let p = left.baseAddress, let q = right.baseAddress else {
            return left.isEmpty && right.isEmpty ? nil : (0, 0)
        }
        let count = min(left.count, right.count)
        if left.count == right.count, p == q || memcmp(p, q, count) == 0 { return nil }
        let block = 512
        guard count >= block else { return (0, 0) }

        // Compare disjoint blocks, then finish the two partial blocks.
        var head = 0, tail = 0
        while head + block <= count, memcmp(p + head, q + head, block) == 0 { head += block }
        if head > 0 {
            while head < count && left[head] == right[head] { head += 1 }
        }
        while head + tail + block <= count,
              memcmp(p + (left.count - tail - block), q + (right.count - tail - block), block) == 0 {
            tail += block
        }
        if tail > 0 {
            while head + tail < count && left[left.count - tail - 1] == right[right.count - tail - 1] {
                tail += 1
            }
        }
        // Stay clear of non-breaking spaces in amounts and punctuation in links.
        func gap(_ byte: UInt8) -> Bool { byte == 32 || (9...13).contains(byte) }
        let prefix = left[..<head].suffix(block).indices
        let suffix = left.suffix(tail).prefix(block).indices
        var start = prefix.last { i in i > 0 && gap(left[i]) && !gap(left[i - 1]) }
        var end = suffix.first { i in i + 1 < left.count && gap(left[i]) && !gap(left[i + 1]) }.map { $0 + 1 }

        // In unspaced prose two adjacent Han characters are separate tokens
        // unless part of a URL. A date separator like 年 only joins digits.
        if (head > 0 && start == nil || tail > 0 && end == nil),
           memchr(p, 47, left.count) == nil, memchr(q, 47, right.count) == nil {
            func adjacent(_ i: Int) -> Bool {
                // E4...E9 starts a three-byte scalar in U+4000...U+9FFF.
                (0xe4...0xe9).contains(left[i - 3]) && (0xe4...0xe9).contains(left[i])
            }
            if start == nil { start = prefix.dropFirst(3).dropLast(2).last(where: adjacent) }
            if end == nil { end = suffix.dropFirst(3).dropLast(2).first(where: adjacent) }
        }
        return (start ?? 0, end.map { left.count - $0 } ?? 0)
    }
}
