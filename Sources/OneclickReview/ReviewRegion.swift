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
        return betweenIdeographs(index, in: text) ? index : nil
    }

    private static func betweenIdeographs(_ index: String.Index, in text: String) -> Bool {
        func ideograph(_ character: Character) -> Bool {
            guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else { return false }
            return (0x4000...0x9fff).contains(scalar.value)
        }
        return ideograph(text[text.index(before: index)]) && ideograph(text[index])
    }

    private static func adjacent(_ bytes: UnsafeBufferPointer<UInt8>, at i: Int) -> Bool {
        // E4...E9 starts a three-byte scalar in U+4000...U+9FFF.
        (0xe4...0xe9).contains(bytes[i - 3]) && (0xe4...0xe9).contains(bytes[i])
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
            if start == nil { start = prefix.dropFirst(3).dropLast(2).last(where: { adjacent(left, at: $0) }) }
            if end == nil { end = suffix.dropFirst(3).dropLast(2).first(where: { adjacent(left, at: $0) }) }
        }
        return (start ?? 0, end.map { left.count - $0 } ?? 0)
    }

    /// Look for a handful of widely separated edits. Only tokenize a small
    /// neighborhood around each one. The caller checks that each change is
    /// unambiguous and that these cuts include enough surrounding tokens.
    static func windows(_ a: Substring, _ b: Substring) -> [(Substring, Substring)]? {
        func slice(_ text: Substring, _ start: Int, _ end: Int) -> Substring? {
            func cut(_ n: Int) -> String.Index? {
                if n == 0 { return text.startIndex }
                if n == text.utf8.count { return text.endIndex }
                let offset = text.utf8.index(text.startIndex, offsetBy: n)
                guard let i = String.Index(offset, within: text.base) else { return nil }
                switch text[i] {
                case " ", "\r", "\n", "\t", "\r\n", "\u{b}", "\u{c}": return i
                default: return betweenIdeographs(i, in: text.base) ? i : nil
                }
            }
            guard let lower = cut(start), let upper = cut(end) else { return nil }
            return text[lower..<upper]
        }

        var first = a, second = b
        return first.withUTF8 { p in second.withUTF8 { q -> [(Substring, Substring)]? in
            guard let l = p.baseAddress, let r = q.baseAddress else { return nil }
            // Prefer ASCII whitespace. Without URLs, consecutive Han
            // characters are also safe cuts, as in sharedEdges.
            var hasSlash: Bool?
            func boundary(_ bytes: UnsafeBufferPointer<UInt8>, in range: Range<Int>, last: Bool = false) -> Int? {
                func gap(_ i: Int) -> Bool {
                    if bytes[i] == 10 && i > 0 && bytes[i - 1] == 13 { return false }
                    return bytes[i] == 32 || (9...13).contains(bytes[i])
                }
                if let at = last ? range.last(where: gap) : range.first(where: gap) { return at }
                if hasSlash == nil { hasSlash = memchr(l, 47, p.count) != nil || memchr(r, 47, q.count) != nil }
                guard hasSlash == false else { return nil }
                func han(_ i: Int) -> Bool { i >= 3 && adjacent(bytes, at: i) }
                return last ? range.last(where: han) : range.first(where: han)
            }

            // Byte limits only bound the probe. A missed cut simply uses
            // the full alignment. Account for replacement lengths by scanning
            // for the first boundary independently on each side.
            let context = 24, reach = 96
            func end(_ bytes: UnsafeBufferPointer<UInt8>, from i: Int) -> Int? {
                if bytes.count - i <= reach { return bytes.count }
                guard let next = boundary(bytes, in: i..<(i + reach)) else { return nil }
                if next + reach >= bytes.count { return bytes.count }
                return boundary(bytes, in: (next + context)..<(next + reach))
            }
            var x = 0, y = 0
            var pairs = [(Substring, Substring)]()
            while x < p.count || y < q.count {
                let n = min(p.count - x, q.count - y)
                var same = 0
                while n - same >= 256, memcmp(l + x + same, r + y + same, 256) == 0 { same += 256 }
                while same < n, p[x + same] == q[y + same] { same += 1 }
                if x + same == p.count && y + same == q.count { break }
                guard pairs.count < 8 else { return nil }
                let start: Int
                if same <= reach {
                    guard pairs.isEmpty else { return nil }
                    start = 0
                } else {
                    let range = (x + same - reach)..<(x + same - context)
                    guard let cut = boundary(p, in: range, last: true) else { return nil }
                    start = cut - x
                }
                guard let u = end(p, from: x + same), let v = end(q, from: y + same),
                      let left = slice(a, x + start, u), let right = slice(b, y + start, v) else { return nil }
                pairs.append((left, right))
                x = u
                y = v
            }
            return pairs.count >= 2 ? pairs : nil
        } }
    }
}
