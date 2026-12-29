import Foundation

/// Byte-exact comparisons for TextKit updates. Swift String equality considers
/// canonically equivalent Unicode sequences equal even when their UTF-16 ranges
/// differ. Avoid re-enumerating a long, unchanged string for every UI refresh.
enum TextSnapshot {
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
}
