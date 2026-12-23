import Foundation

/// An in-memory review of a completed draft. Shared text stays byte-for-byte
/// intact. Every edit can independently keep the input or take the proposal.
struct DraftReview: Sendable {
    struct Edit: Identifiable, Sendable {
        let id: Int
        let line: Int
        let original: Substring
        let proposed: Substring
    }

    static let byteLimit = 128 * 1_024
    static let groupLimit = 256
    private static let alignmentBudget = 1_000_000
    let edits: [Edit]
    let grouped: Bool
    private let unchanged: [Substring]

    static func supported(_ input: String, _ result: String) -> Bool {
        input.utf8.count <= byteLimit && result.utf8.count <= byteLimit
    }

    struct Preview: Sendable {
        let text: String
        /// TextKit positions, including zero-length ranges for deletions.
        let ranges: [NSRange]
    }

    func preview(rejecting exclusions: Set<Int>) -> Preview {
        var value = ""
        var ranges = [NSRange]()
        var offset = 0
        for edit in edits {
            let prefix = unchanged[edit.id]
            let part = exclusions.contains(edit.id) ? edit.original : edit.proposed
            value.append(contentsOf: prefix)
            value.append(contentsOf: part)
            offset += prefix.utf16.count
            let range = NSRange(location: offset, length: part.utf16.count)
            ranges.append(range)
            offset = NSMaxRange(range)
        }
        if let tail = unchanged.last { value.append(contentsOf: tail) }
        return Preview(text: value, ranges: ranges)
    }

    func context(for edit: Edit) -> (left: Substring, right: Substring) {
        (unchanged[edit.id].suffix(20), unchanged[edit.id + 1].prefix(20))
    }

    /// Run only when the user opens Review. No work is added to live typing.
    static func compare(_ input: String, _ result: String) async throws -> DraftReview? {
        guard supported(input, result) else { return nil }
        try Task.checkCancellation()
        var identifiers = [[UInt8]: Int]()
        let before = try tokens(input, identifiers: &identifiers)
        let after = try tokens(result, identifiers: &identifiers)
        let alignment = try anchors(before, after)
        var ranges = [(Range<String.Index>, Range<String.Index>)]()
        var left = input.startIndex, right = result.startIndex
        func visit(_ end: String.Index, _ next: String.Index) {
            if (left != end || right != next) && !input[left..<end].utf8.elementsEqual(result[right..<next].utf8) {
                ranges.append((left..<end, right..<next))
            }
        }
        for (i, j) in alignment.matches {
            visit(before[i].range.lowerBound, after[j].range.lowerBound)
            left = before[i].range.upperBound
            right = after[j].range.upperBound
        }
        visit(input.endIndex, result.endIndex)
        try Task.checkCancellation()

        // Bound UI work even if every line in a paste has a spacing change.
        let size = max(1, (ranges.count + groupLimit - 1) / groupLimit)
        var edits = [Edit]()
        var shared = [Substring]()
        var cursor = input.startIndex
        var line = 1
        for index in stride(from: 0, to: ranges.count, by: size) {
            let first = ranges[index], last = ranges[min(index + size, ranges.count) - 1]
            let prefix = input[cursor..<first.0.lowerBound]
            let original = input[first.0.lowerBound..<last.0.upperBound]
            let proposed = result[first.1.lowerBound..<last.1.upperBound]
            line += prefix.lazy.filter(\.isNewline).count
            shared.append(prefix)
            edits.append(Edit(id: edits.count, line: line, original: original, proposed: proposed))
            line += original.lazy.filter(\.isNewline).count
            cursor = last.0.upperBound
        }
        shared.append(input[cursor...])
        return DraftReview(edits: edits, grouped: alignment.coarse || size > 1, unchanged: shared)
    }

    private struct Token {
        let id: Int
        let range: Range<String.Index>
    }

    /// Whitespace is part of the gap between anchors, so a long reflow or
    /// indentation change stays linear. Preserve every extended grapheme,
    /// including multi-scalar emoji, and match spellings by their exact bytes.
    private static func tokens(_ text: String, identifiers: inout [[UInt8]: Int]) throws -> [Token] {
        var result = [Token]()
        var cursor = text.startIndex
        func isWord(_ character: Character) -> Bool {
            guard let scalar = character.unicodeScalars.first, scalar.value < 0x2000 else { return false }
            return character.isLetter || character.isNumber || character == "_"
        }
        while cursor < text.endIndex {
            if result.count.isMultiple(of: 512) { try Task.checkCancellation() }
            let first = cursor, character = text[cursor]
            cursor = text.index(after: cursor)
            if character.isWhitespace { continue }
            if isWord(character) {
                while cursor < text.endIndex && isWord(text[cursor]) { cursor = text.index(after: cursor) }
            }
            let range = first..<cursor
            let bytes = Array(text[range].utf8)
            let id = identifiers[bytes] ?? identifiers.count
            identifiers[bytes] = id
            result.append(Token(id: id, range: range))
        }
        return result
    }

    /// Trim identical edges first, then align the changed middle with a bounded
    /// longest-common-subsequence table. Large rewrites stay a single edit.
    private static func anchors(_ a: [Token], _ b: [Token]) throws -> (matches: [(Int, Int)], coarse: Bool) {
        var matches = [(Int, Int)]()
        var start = 0, left = a.count, right = b.count
        while start < min(left, right), a[start].id == b[start].id {
            matches.append((start, start))
            start += 1
        }
        while min(left, right) > start, a[left - 1].id == b[right - 1].id {
            left -= 1
            right -= 1
        }
        let rows = left - start, cols = right - start
        let coarse = rows * cols > alignmentBudget
        if !coarse, rows > 0, cols > 0 {
            // min(rows, cols) <= 1000 under the budget, so UInt16 is ample.
            let width = cols + 1
            var lengths = [UInt16](repeating: 0, count: (rows + 1) * width)
            for i in (0..<rows).reversed() {
                if i.isMultiple(of: 64) { try Task.checkCancellation() }
                for j in (0..<cols).reversed() {
                    let offset = i * width + j
                    lengths[offset] = a[start + i].id == b[start + j].id
                        ? lengths[offset + width + 1] + 1
                        : max(lengths[offset + width], lengths[offset + 1])
                }
            }
            var i = 0, j = 0
            while i < rows, j < cols {
                let offset = i * width + j
                if a[start + i].id == b[start + j].id {
                    matches.append((start + i, start + j))
                    i += 1
                    j += 1
                } else if lengths[offset + width] >= lengths[offset + 1] {
                    i += 1
                } else {
                    j += 1
                }
            }
        }
        for i in 0..<(a.count - left) { matches.append((left + i, right + i)) }
        return (matches, coarse)
    }
}
