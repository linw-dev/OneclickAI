#if !ONECLICK_PORTABLE
import Foundation
#endif

/// An in-memory review of a completed draft. Shared text stays byte-for-byte
/// intact. Every edit can independently keep the input or take the proposal.
public struct DraftReview: Sendable {
    /// A replacement, insertion or deletion. The slices retain their source strings.
    public struct Edit: Identifiable, Sendable {
        /// Zero-based position in this review only. A new comparison starts over at zero.
        public let id: Int
        /// One-based starting line in the original draft.
        public let line: Int
        public let original: Substring
        public let proposed: Substring
        public let details: ReviewDetails
        fileprivate let prefixUnits: Int
        fileprivate let originalUnits: Int
        fileprivate let proposedUnits: Int
    }

    /// Maximum UTF-8 byte count of each draft.
    public static let byteLimit = 128 * 1_024
    /// Maximum number of independently selectable changes.
    public static let groupLimit = 256
    private static let alignmentBudget = 1_000_000
    /// Changes in document order, empty when the UTF-8 bytes are identical.
    public let edits: [Edit]
    /// True when the alignment or edit budget required coarser changes.
    public let grouped: Bool
    // One prefix per edit followed by the final tail, all sliced from the original.
    private let unchanged: [Substring]

    public static func supported(_ input: String, _ result: String) -> Bool {
        input.utf8.count <= byteLimit && result.utf8.count <= byteLimit
    }

    /// An immutable result that can be reused while navigating between changes.
    public final class Preview: Sendable {
        public let text: String
        /// UTF-16 ranges in `text`, in edit order. An empty slice has length zero.
        public let ranges: [NSRange]

        init(text: String, ranges: [NSRange]) {
            self.text = text
            self.ranges = ranges
        }
    }

    // A UTF-16 count on a short slice can build an index for the entire
    // document. Count just this slice once when constructing each edit.
    private static func utf16Length(_ value: Substring) -> Int {
        value.utf8.withContiguousStorageIfAvailable { bytes in
            // Each byte except a continuation (10xxxxxx) starts a scalar
            // worth one UTF-16 unit. Four-byte scalars (11110xxx) need two.
            let buffer = UnsafeRawBufferPointer(bytes)
            var count = bytes.count, offset = 0
            while offset <= bytes.count - 8 {
                let word = buffer.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
                // Count the high bit of each byte whose prefix matches.
                let high = word & 0x8080_8080_8080_8080
                let continuation = high & ~(word << 1)
                let supplementary = high & (word << 1) & (word << 2) & (word << 3)
                count -= continuation.nonzeroBitCount
                count += supplementary.nonzeroBitCount
                offset += 8
            }
            for byte in bytes[offset...] {
                if byte & 0xc0 == 0x80 { count -= 1 }
                if byte >= 0xf0 { count += 1 }
            }
            return count
        } ?? value.utf16.count
    }

    /// Keep the original slices for the specified local edit IDs and accept
    /// the remaining changes. IDs outside this review's bounds are ignored.
    public func preview(rejecting exclusions: Set<Int> = []) -> Preview {
        // A uniform decision already has the exact string in one of the two drafts.
        let intact: String?
        if exclusions.isEmpty {
            intact = edits.first?.proposed.base ?? unchanged[0].base
        } else if exclusions.count >= edits.count && edits.indices.allSatisfy(exclusions.contains) {
            intact = unchanged[0].base
        } else {
            intact = nil
        }
        var value = ""
        var ranges = [NSRange]()
        ranges.reserveCapacity(edits.count)
        var offset = 0
        for edit in edits {
            let keep = exclusions.contains(edit.id)
            if intact == nil {
                value.append(contentsOf: unchanged[edit.id])
                value.append(contentsOf: keep ? edit.original : edit.proposed)
            }
            offset += edit.prefixUnits
            let range = NSRange(location: offset, length: keep ? edit.originalUnits : edit.proposedUnits)
            ranges.append(range)
            offset = range.location + range.length
        }
        if intact == nil, let tail = unchanged.last { value.append(contentsOf: tail) }
        return Preview(text: intact ?? value, ranges: ranges)
    }

    /// Up to 20 unchanged characters on each side, or nil for an unknown index.
    public func context(for id: Int) -> (left: Substring, right: Substring)? {
        guard edits.indices.contains(id) else { return nil }
        return (unchanged[id].suffix(20), unchanged[id + 1].prefix(20))
    }

    /// Compare two complete drafts locally. Returns nil if either exceeds
    /// `byteLimit`. Cancellation throws `CancellationError`.
    public static func compare(_ input: String, _ result: String) async throws -> DraftReview? {
        try compareContents(input, result)
    }

    // The asynchronous API keeps the native cancellation points. The browser
    // calls the same algorithm synchronously inside a disposable Web Worker.
    static func compareContents(_ input: String, _ result: String) throws -> DraftReview? {
        guard supported(input, result) else { return nil }
        try Task.checkCancellation()
        guard var (old, new) = try ReviewRegion.changed(input, result) else {
            try Task.checkCancellation()
            return DraftReview(edits: [], grouped: false, unchanged: [input[...]])
        }
        var coarse = false
        var ranges = [Change]()
        // Retain the original budget signal even when nearby edits coalesce.
        var rawCount = 0
        func visit(_ oldRange: Range<String.Index>, _ newRange: Range<String.Index>, splitPhrase: Bool = true) {
            guard !oldRange.isEmpty || !newRange.isEmpty else { return }
            var original = input[oldRange], proposed = result[newRange]
            guard !original.utf8.elementsEqual(proposed.utf8) else { return }
            // Keep a changed order suffix with the serial, but let the
            // following description or price remain a separate decision.
            if !coarse, let prior = ranges.last, prior.2.contains(.number),
               let x = ReviewDetails.codeEnd(original, after: input[prior.0]),
               let y = ReviewDetails.codeEnd(proposed, after: result[prior.1]),
               ReviewDetails.inChange(original).isEmpty, ReviewDetails.inChange(proposed).isEmpty {
                ranges[ranges.count - 1] = (prior.0.lowerBound..<x, prior.1.lowerBound..<y, prior.2)
                original = original[x...]
                proposed = proposed[y...]
                if original.utf8.elementsEqual(proposed.utf8) {
                    rawCount += 1
                    return
                }
            }
            // A shared newline belongs to the preceding text. Including it
            // in the change would report the previous line and highlight it.
            // For spacing edits keep the full run of dots or tabs visible.
            let spacing = original.allSatisfy(\.isWhitespace) && proposed.allSatisfy(\.isWhitespace)
            while let first = original.first, spacing ? first.isNewline : first.isWhitespace, let other = proposed.first,
                  first.utf8.elementsEqual(other.utf8) {
                original.removeFirst()
                proposed.removeFirst()
            }
            while let last = original.last, spacing ? last.isNewline : last.isWhitespace, let other = proposed.last,
                  last.utf8.elementsEqual(other.utf8) {
                original.removeLast()
                proposed.removeLast()
            }
            let details: ReviewDetails = spacing ? [] :
                ReviewDetails.inChange(original).union(ReviewDetails.inChange(proposed))
            if splitPhrase, !coarse, details == .number,
               let (a, b) = ReviewDetails.adjacentValues(original, proposed) {
                visit(original.startIndex..<a.lowerBound, proposed.startIndex..<b.lowerBound, splitPhrase: false)
                visit(a.upperBound..<original.endIndex, b.upperBound..<proposed.endIndex, splitPhrase: false)
                return
            }
            if splitPhrase, !coarse, details.contains(.link),
               let a = ReviewDetails.linkInPhrase(original), let b = ReviewDetails.linkInPhrase(proposed),
               (original.startIndex == a.startIndex) == (proposed.startIndex == b.startIndex),
               (original.endIndex == a.endIndex) == (proposed.endIndex == b.endIndex),
               !a.utf8.elementsEqual(b.utf8) {
                visit(original.startIndex..<a.startIndex, proposed.startIndex..<b.startIndex, splitPhrase: false)
                visit(a.startIndex..<a.endIndex, b.startIndex..<b.endIndex, splitPhrase: false)
                visit(a.endIndex..<original.endIndex, b.endIndex..<proposed.endIndex, splitPhrase: false)
                return
            }
            rawCount += 1
            var change: Change = (original.startIndex..<original.endIndex, proposed.startIndex..<proposed.endIndex, details)
            // A shared 午, $ or ° can separate changes to the same value.
            // Reunite them before a group boundary can split the pair.
            if !coarse, let prior = ranges.last,
               details.contains(.number) || prior.2.contains(.number) || ReviewDetails.isEnglishMonth(original) {
                let earlier = input[prior.0], later = result[prior.1]
                if let (a, b) = ReviewDetails.fieldStarts(original, proposed, after: earlier, later) {
                    while let part = ranges.last, part.0.upperBound > a || part.1.upperBound > b {
                        ranges.removeLast()
                        change = (part.0.lowerBound..<original.endIndex, part.1.lowerBound..<proposed.endIndex,
                                  change.2.union(part.2))
                    }
                } else if details.contains(.number)
                    ? ReviewDetails.joinsPrice(original, proposed, after: earlier, later)
                    : ReviewDetails.bindsUnit(original, to: earlier) && ReviewDetails.bindsUnit(proposed, to: later) {
                    ranges.removeLast()
                    change = (prior.0.lowerBound..<original.endIndex, prior.1.lowerBound..<proposed.endIndex,
                              change.2.union(prior.2))
                }
            }
            ranges.append(change)
        }
        let direct = try ReviewDetails.scaleGaps(old, new) ?? ReviewFields.numberedChoices(input, result)
        if let direct {
            ranges = direct
            rawCount = direct.count
        } else if min(old.utf8.count, new.utf8.count) >= 4_096,
           let substitutions = try isolatedSubstitutions(old, new) {
            for (x, y) in substitutions { visit(x, y) }
        } else {
            var identifiers = [[UInt8]: Int]()
            var before = try tokens(old, identifiers: &identifiers)
            var after = try tokens(new, identifiers: &identifiers)
            // Matching always favors the prefix. A repeated token in a shared
            // suffix could still extend that prefix on just one side.
            if old.endIndex < input.endIndex, before.count != after.count,
               zip(before, after).allSatisfy({ $0.id == $1.id }) {
                before += try tokens(input[old.endIndex...], identifiers: &identifiers)
                after += try tokens(result[new.endIndex...], identifiers: &identifiers)
                old = input[old.startIndex...]
                new = result[new.startIndex...]
            }
            var alignment = try anchors(before, after)
            coarse = alignment.coarse
            var left = old.startIndex, right = new.startIndex
            func anchor(_ x: Range<String.Index>, _ y: Range<String.Index>) {
                visit(left..<x.lowerBound, right..<y.lowerBound)
                left = x.upperBound
                right = y.upperBound
            }
            var moved = [ReviewFields.Pair]()
            var cuts = try ReviewFields.boundaries(old, new, before, after, coarse: coarse,
                                                    matches: &alignment.matches, moved: &moved)[...]
            for (offset, (i, j)) in alignment.matches.enumerated() {
                if offset.isMultiple(of: 1_024) { try Task.checkCancellation() }
                let x = before[i].range, y = after[j].range
                while let (a, b) = cuts.first, a.upperBound <= x.lowerBound, b.upperBound <= y.lowerBound {
                    if cuts.count.isMultiple(of: 1_024) { try Task.checkCancellation() }
                    anchor(a, b)
                    cuts.removeFirst()
                }
                anchor(x, y)
            }
            for (index, pair) in cuts.enumerated() {
                if index.isMultiple(of: 1_024) { try Task.checkCancellation() }
                anchor(pair.0, pair.1)
            }
            visit(left..<old.endIndex, right..<new.endIndex)
            // Two choices can move a word across a stable time or
            // address. Keep the choice atomic, retaining only cues from
            // actual edits on each side of the unchanged value.
            for (x, y) in moved where ranges.count <= groupLimit {
                guard let i = ranges.firstIndex(where: { $0.0.contains(x.lowerBound) }),
                      let j = ranges.firstIndex(where: { $0.1.contains(y.lowerBound) }), i != j else { continue }
                let start = min(i, j), end = max(i, j)
                let first = ranges[start], last = ranges[end]
                let cues = ranges[start...end].reduce(into: ReviewDetails()) { $0.formUnion($1.2) }
                ranges[start] = (first.0.lowerBound..<last.0.upperBound, first.1.lowerBound..<last.1.upperBound, cues)
                ranges.removeSubrange((start + 1)...end)
            }
        }
        try Task.checkCancellation()

        // A common currency symbol and a billing interval can make two
        // edits per amount. Allow both halves before the UI groups them.
        if direct == nil, !coarse, ranges.count <= groupLimit * 2 {
            ReviewDetails.markLabels(input, result, &ranges)
            if rawCount <= groupLimit, ranges.count <= groupLimit {
                try ReviewFields.protectTaskTimes(input, result, &ranges)
            }
            rawCount = max(rawCount, ranges.count)
        }

        // Bound UI work even if every line in a paste has a spacing change.
        var size = max(1, (ranges.count + groupLimit - 1) / groupLimit)
        if direct == nil, !coarse, rawCount <= groupLimit {
            if ranges.count > 1 && rotatedProse(input, result, ranges) {
                size = ranges.count
            } else {
                try refineMeasurements(input, result, &ranges)
            }
        }
        var edits = [Edit]()
        var shared = [Substring]()
        var cursor = input.startIndex
        var line = 1
        for index in stride(from: 0, to: ranges.count, by: size) {
            let end = min(index + size, ranges.count)
            let first = ranges[index], last = ranges[end - 1]
            let prefix = input[cursor..<first.0.lowerBound]
            let original = input[first.0.lowerBound..<last.0.upperBound]
            let proposed = result[first.1.lowerBound..<last.1.upperBound]
            line += lineBreaks(prefix)
            shared.append(prefix)
            // Group only the signals from actual edits. An unchanged date
            // between two grouped whitespace edits needs no extra check.
            var details = ReviewDetails()
            for change in ranges[index..<end] { details.formUnion(change.2) }
            edits.append(Edit(id: edits.count, line: line, original: original, proposed: proposed, details: details,
                              prefixUnits: utf16Length(prefix), originalUnits: utf16Length(original),
                              proposedUnits: utf16Length(proposed)))
            if end < ranges.count { line += lineBreaks(original) }
            cursor = last.0.upperBound
        }
        try Task.checkCancellation()
        shared.append(input[cursor...])
        return DraftReview(edits: edits, grouped: coarse || rawCount > groupLimit, unchanged: shared)
    }

    // Refine fields only after deciding which changes need to travel
    // together. Never cross an earlier edit or borrow a different row.
    private static func refineMeasurements(_ a: String, _ b: String, _ edits: inout [Change]) throws {
        var rowDelta = 0, checked = 0
        func aligned(_ index: Int) throws -> Bool {
            try Task.checkCancellation()
            // Unchanged spans contribute the same number of line breaks.
            while checked < index {
                let part = edits[checked]
                rowDelta += lineBreaks(a[part.0]) - lineBreaks(b[part.1])
                checked += 1
            }
            return rowDelta == 0
        }
        for i in edits.indices {
            let current = edits[i]
            if current.2.isEmpty {
                guard current.0.isEmpty != current.1.isEmpty,
                      let (x, y) = ReviewDetails.missingUnit(a[current.0], b[current.1]),
                      i == 0 || (x.lowerBound >= edits[i - 1].0.upperBound && y.lowerBound >= edits[i - 1].1.upperBound),
                      a.utf8[x.lowerBound..<current.0.lowerBound].elementsEqual(b.utf8[y.lowerBound..<current.1.lowerBound]),
                      try aligned(i) else { continue }
                edits[i] = (x, y, .number)
                continue
            }
            guard current.2 == .number, i > 0, edits[i - 1].2.isEmpty else { continue }
            let prior = edits[i - 1]
            guard let (x, y) = ReviewDetails.quantityAfterLabel(a[current.0], b[current.1], after: prior),
                  i + 1 == edits.count ||
                    (x.upperBound <= edits[i + 1].0.lowerBound && y.upperBound <= edits[i + 1].1.lowerBound),
                  try aligned(i) else { continue }
            edits[i - 1] = (prior.0.lowerBound..<x.lowerBound, prior.1.lowerBound..<y.lowerBound, [])
            edits[i] = (x, y, .number)
        }
    }

    // A partial rotation can lose or repeat an entire sentence. Check
    // only a short block starting at a line boundary. A byte sum can
    // rule out ordinary replacements, never establish a match.
    private static func rotatedProse(_ input: String, _ result: String, _ changes: [Change]) -> Bool {
        guard let first = changes.first, let last = changes.last else { return false }
        let a = input[first.0.lowerBound..<last.0.upperBound]
        let b = result[first.1.lowerBound..<last.1.upperBound]
        func sum(_ value: Substring) -> UInt8? {
            value.utf8.withContiguousStorageIfAvailable { $0.reduce(0, &+) }
        }
        let n = a.utf8.count
        guard (8...2_048).contains(n), n == b.utf8.count, a.first?.isLetter == true,
              a.base.unicodeScalars[..<a.startIndex].last.map({ Character($0).isNewline }) != false
        else { return false }
        if let x = sum(a), let y = sum(b), x != y { return false }
        // Two individual word replacements stay independent.
        func word(_ part: Substring) -> Bool { !part.isEmpty && part.allSatisfy(ReviewDetails.isWord) }
        if changes.count == 2, changes.allSatisfy({ word(input[$0.0]) && word(result[$0.1]) }) { return false }
        guard a.utf8.contains(where: { (10...13).contains($0) || $0 == 33 || $0 == 46 || $0 == 63 || $0 >= 128 })
        else { return false }

        func stop(_ c: Character) -> Bool { ".!?。！？".contains(c) }
        // The last full stop is often a shared anchor.
        var end = a.endIndex
        if a.last?.isNewline != true, end < a.base.endIndex {
            // Do not read a long combining sequence after the change or
            // borrow the dot from a shared filename extension.
            let scalars = a.base.unicodeScalars
            let c = Character(scalars[end])
            if stop(c) {
                let next = scalars.index(after: end)
                guard !c.isASCII || next == scalars.endIndex || scalars[next].properties.isWhitespace,
                      let boundary = String.Index(next, within: a.base) else { return false }
                end = boundary
            } else if !c.isNewline { return false }
        }
        let text = a.base[a.startIndex..<end]
        var parts = [Substring]()
        var start = text.startIndex, prose = false, numbered = false
        for i in text.indices {
            let c = text[i], next = text.index(after: i)
            if c == "\t" || c == "|" { return false }
            if start == i && c.isWhitespace { start = next; continue }
            let terminal = stop(c) && (!c.isASCII || next == end || text[next].isWhitespace)
            if terminal || c.isNewline && next < end && text[next].isNewline { prose = true }
            if !terminal && !c.isNewline && next < end { continue }
            let part = text[start..<(c.isNewline ? i : next)]
            guard let first = part.first, first.isLetter,
                  first.unicodeScalars.first?.properties.isIdeographic == true || part.contains(" "),
                  part.lazy.filter(\.isLetter).prefix(3).count == 3 else { return false }
            if part.contains(where: \.isNumber) {
                guard !numbered else { return false }
                numbered = true
            }
            parts.append(part)
            start = next
        }

        // Try only the first possible pivot, even for repeated lines.
        var rest = b.base.utf8[b.startIndex...].prefix(text.utf8.count)
        guard prose, parts.count > 1, let last = parts.last,
              let shift = parts.firstIndex(where: { rest.starts(with: $0.utf8) }), shift > 0
        else { return false }
        for i in parts.indices {
            if i > 0 {
                let gap = text.utf8[parts[i - 1].endIndex..<parts[i].startIndex]
                guard rest.starts(with: gap) else { return false }
                rest = rest.dropFirst(gap.count)
            }
            let words = parts[(i + shift) % parts.count].utf8
            guard rest.starts(with: words) else { return false }
            rest = rest.dropFirst(words.count)
        }
        return rest.elementsEqual(text.utf8[last.endIndex...])
    }

    // The high bit is set in each zero byte. Clearing the high bits
    // before adding 127 prevents carries into adjacent bytes.
    private static func zeroBytes(_ x: UInt64) -> UInt64 {
        let low: UInt64 = 0x7f7f_7f7f_7f7f_7f7f
        return ~(((x & low) &+ low) | x | low)
    }

    // CRLF is one newline. The remaining scalars counted by isNewline
    // are ASCII, U+0085, U+2028 and U+2029.
    private static func lineBreaks(_ text: Substring) -> Int {
        text.utf8.withContiguousStorageIfAvailable { bytes in
            // The UTF-8 view is well formed, so 2- and 3-byte leading
            // bytes always have the indicated continuation bytes.
            var lines = 0, offset = 0
            let raw = UnsafeRawBufferPointer(bytes)
            let ones: UInt64 = 0x0101_0101_0101_0101
            // Classify 8 starting bytes with 2 bytes of lookahead, including
            // CRLF and Unicode separators that span adjacent blocks.
            while bytes.count - offset >= 10 {
                let a = raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
                let b = raw.loadUnaligned(fromByteOffset: offset + 1, as: UInt64.self)
                let c = raw.loadUnaligned(fromByteOffset: offset + 2, as: UInt64.self)
                // Mask the low bit for 10/11 and 12/13. In a CRLF only
                // the LF contributes one line.
                let even = a & ~ones
                let ascii = zeroBytes(even ^ (10 * ones)) | zeroBytes(even ^ (12 * ones))
                let crlf = zeroBytes((a ^ (13 * ones)) | (b ^ (10 * ones)))
                let nel = zeroBytes((a ^ (0xc2 * ones)) | (b ^ (0x85 * ones)))
                let separator = zeroBytes((a ^ (0xe2 * ones)) | (b ^ (0x80 * ones)) | ((c | ones) ^ (0xa9 * ones)))
                lines += ((ascii & ~crlf) | nel | separator).nonzeroBitCount
                offset += 8
            }
            while offset < bytes.count {
                let width = ReviewRegion.breakWidth(bytes, at: offset)
                if width > 0 { lines += 1 }
                offset += max(1, width)
            }
            return lines
        } ?? text.lazy.filter(\.isNewline).count
    }

    typealias Change = (Range<String.Index>, Range<String.Index>, ReviewDetails)
    private typealias Token = ReviewFields.Token

    /// Whitespace is part of the gap between anchors, so a long reflow or
    /// indentation change stays linear. Preserve every extended grapheme,
    /// including multi-scalar emoji, and match spellings by their exact bytes.
    private static func tokens(_ text: Substring, identifiers: inout [[UInt8]: Int]) throws -> [Token] {
        var result = [Token]()
        var cursor = text.startIndex
        let bytes = text.utf8
        let ascii = bytes.allSatisfy { $0 < 128 }
        // Dates and times often contain colons without a single URL.
        let links = bytes.contains(58) && bytes.contains(47)
        func isWord(_ byte: UInt8) -> Bool {
            byte == 95 || (48...57).contains(byte) || (97...122).contains(byte | 32)
        }
        // Don't split a prefixed price or an ISO time at the decimal
        // point or colon. Ordinary codes like SKU1,23 stay separate.
        func finishWord(from start: String.Index, to end: String.Index) -> String.Index {
            guard end < text.endIndex else { return end }
            let word = bytes[start..<end]
            switch bytes[end] {
            case 36: // US$ or HK$ followed by the amount.
                guard word.count <= 3, word.allSatisfy({ (65...90).contains($0) }) else { return end }
                return ReviewDetails.numberEnd(text[text.index(after: end)...]) ?? end
            case 58: // T14:30, AM9:15
                let prefix: Int
                if word.count == 3, word.first == 84 {
                    prefix = 1
                } else if (3...4).contains(word.count),
                          let lead = word.first, lead | 32 == 97 || lead | 32 == 112,
                          word.dropFirst().first.map({ $0 | 32 }) == 109 {
                    prefix = 2
                } else { return end }
                guard word.dropFirst(prefix).allSatisfy({ (48...57).contains($0) }) else { return end }
            case 46 where word.count > 1 && word.first.map({ $0 | 32 }) == 118 &&
                word.dropFirst().allSatisfy({ (48...57).contains($0) }):
                // A version such as v1.2.3 must not be split at its first dot.
                break
            case 39, 44, 46, 128...255:
                guard word.count > 3, word.prefix(3).allSatisfy({ (65...90).contains($0) }),
                      word.dropFirst(3).allSatisfy({ (48...57).contains($0) }),
                      ReviewDetails.currencyCodes.contains(String(decoding: word.prefix(3), as: UTF8.self))
                else { return end }
            default: return end
            }
            return ReviewDetails.numberEnd(text[text.index(before: end)...]) ?? end
        }
        var scanned = 0
        while cursor < text.endIndex {
            if scanned.isMultiple(of: 512) { try Task.checkCancellation() }
            scanned += 1
            let first = cursor
            let byte = bytes[cursor]
            if links, byte == 104 || byte == 72, let end = ReviewDetails.linkEnd(text[first...]) {
                cursor = end
            } else if (48...57).contains(byte) || byte == 43 || byte == 45 ||
                        (byte >= 128 && (ReviewDetails.isDigit(text.unicodeScalars[cursor]) ||
                                        text.unicodeScalars[cursor] == "−")),
                      let end = ReviewDetails.numberEnd(text[first...]) {
                cursor = end
            } else if ascii {
                // CR and LF are both skipped. Every other ASCII byte is
                // already a whole character, including punctuation and NUL.
                bytes.formIndex(after: &cursor)
                if byte == 32 || (9...13).contains(byte) { continue }
                if isWord(byte) {
                    while cursor < text.endIndex && isWord(bytes[cursor]) { bytes.formIndex(after: &cursor) }
                    cursor = finishWord(from: first, to: cursor)
                }
            } else {
                let character = text[cursor]
                cursor = text.index(after: cursor)
                if character.isWhitespace { continue }
                if ReviewDetails.isWord(character) {
                    while cursor < text.endIndex && ReviewDetails.isWord(text[cursor]) { cursor = text.index(after: cursor) }
                    cursor = finishWord(from: first, to: cursor)
                }
            }
            let range = first..<cursor
            let spelling = bytes[range]
            let id: Int
            if spelling.count < MemoryLayout<Int>.size {
                // Pack short spellings directly. The leading 1 distinguishes
                // embedded zeroes, and only long tokens get negative IDs.
                id = spelling.reduce(1) { ($0 << 8) | Int($1) }
            } else {
                let key = Array(spelling)
                id = identifiers[key] ?? (-1 - identifiers.count)
                identifiers[key] = id
            }
            result.append(Token(id: id, range: range))
        }
        return result
    }

    /// A match can move at most k places. Greedily take the earliest
    /// available match in each band. Failure proves that some token in
    /// the core must be skipped, even if its changed spelling recurs.
    private static func mustSkip(_ x: [Token], _ y: [Token], core: Range<Int>, k: Int) -> Bool {
        var next = 0
        for i in core {
            next = max(next, i - k)
            let end = min(y.count, i + k + 1)
            while next < end && x[i].id != y[next].id { next += 1 }
            if next >= end { return true }
            next += 1
        }
        return false
    }

    // k substitutions suffice to reach the end of two equal-length
    // token lists. At distance 2k Myers visits the center before the
    // positive diagonals, so it compares on at most 4k diagonals. Each
    // comparison advances the position on that diagonal, even after a
    // mismatch (the next visit includes a deletion and an insertion).
    private static func withinBudget(_ a: Substring, _ b: Substring, substitutions k: Int) -> Bool {
        if k == 0 { return true }
        let limit = alignmentBudget / (4 * k)
        if min(a.utf8.count, b.utf8.count) <= limit { return true }
        // Each token needs at least one scalar other than an ASCII space
        // or line break. Count possible starts, leaving any final partial
        // block in the estimate. This only tightens an upper bound.
        return a.utf8.withContiguousStorageIfAvailable { bytes in
            let raw = UnsafeRawBufferPointer(bytes)
            let ones: UInt64 = 0x0101_0101_0101_0101
            var bound = bytes.count, offset = 0
            while offset <= bytes.count - 8 {
                let word = raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
                let continuations = word & ~(word << 1) & (128 * ones)
                let space = zeroBytes(word ^ (32 * ones))
                let even = word & ~ones
                let breaks = zeroBytes(even ^ (10 * ones)) | zeroBytes(even ^ (12 * ones))
                bound -= (continuations | space | breaks).nonzeroBitCount
                if bound <= limit { return true }
                offset += 8
            }
            return false
        } ?? (utf16Length(a) <= limit)
    }

    // Keep both token lists so a changed space or phrase can use the
    // same neighborhoods without a second scan or a new ID dictionary.
    private typealias SparseWindow = (Substring, Substring, [Token], [Token])

    // A number or its spacing can be just one component of a size.
    // Include enough context for all three dimensions and their units.
    // ReviewFields can rule out regrouping by the full token count.
    private static func nearDimension(_ old: Substring, _ new: Substring) -> Bool {
        ReviewDetails.mayContainSize(old, within: 192, requiringNumber: true)
            || ReviewDetails.mayContainSize(new, within: 192, requiringNumber: true)
    }

    /// A short phrase or its inner spacing can change, as in “25°C” → “68 °F”.
    /// A space costs no token. With k substitutions, each changed token
    /// absent from the opposite k-band forces a skip. Forcing all k skips
    /// on both sides leaves only the matching tokens, in their original slots.
    private static func alignedRuns(
        _ a: Substring, _ b: Substring, _ windows: [SparseWindow]
    ) throws -> [ReviewFields.Pair]? {
        var k = 0
        for (_, _, x, y) in windows {
            for i in x.indices where x[i].id != y[i].id { k += 1 }
        }
        guard k <= 8, withinBudget(a, b, substitutions: k) else { return nil }

        var changes = [(Token, Token)]()
        var edits = [ReviewFields.Pair]()
        var nearSize = false
        for (old, new, x, y) in windows {
            try Task.checkCancellation()
            let head = old.startIndex == a.startIndex && new.startIndex == b.startIndex
            let tail = old.endIndex == a.endIndex && new.endIndex == b.endIndex
            // Keep the interval after the last matched token open until
            // the next anchor. The last iteration flushes a trailing edit.
            var p = old.startIndex, q = new.startIndex
            for i in 0...x.count {
                let end = i == x.count
                let l = end ? old.endIndex : x[i].range.lowerBound
                let r = end ? new.endIndex : y[i].range.lowerBound
                let u = old[(i == 0 ? p : x[i - 1].range.upperBound)..<l]
                let v = new[(i == 0 ? q : y[i - 1].range.upperBound)..<r]
                let changed = !end && x[i].id != y[i].id
                let prior = i > 0 && x[i - 1].id != y[i - 1].id
                let gap = !u.utf8.elementsEqual(v.utf8)
                if gap {
                    guard i > 0, !end, u.utf8.count <= 3, v.utf8.count <= 3,
                          u.allSatisfy(ReviewDetails.space), v.allSatisfy(ReviewDetails.space) else { return nil }
                } else if prior && changed && !u.isEmpty {
                    // Keep potential field separators (tabs, clocks, links)
                    // in the full pass. Two ordinary words need no extra cut.
                    guard u == " ", old[x[i - 1].range].allSatisfy(\.isLetter),
                          new[y[i - 1].range].allSatisfy(\.isLetter),
                          old[x[i].range].allSatisfy(\.isLetter),
                          new[y[i].range].allSatisfy(\.isLetter) else { return nil }
                }
                if changed {
                    // Every earlier change already forced a skip on each
                    // side. Even if all k opposite skips came first, the
                    // lead at this token can be at most k minus that count.
                    let ahead = k - changes.count
                    guard head || i >= k, tail || x.count - i > ahead else { return nil }
                    for j in max(0, i - k)..<min(i + ahead + 1, x.count) {
                        if x[j].id == y[i].id || y[j].id == x[i].id { return nil }
                    }
                    changes.append((x[i], y[i]))
                    continue
                }
                if gap || prior {
                    guard edits.count < 16 else { return nil }
                    nearSize = nearSize || nearDimension(old[p..<l], new[q..<r])
                    edits.append((p..<l, q..<r))
                }
                if !end { p = x[i].range.upperBound; q = y[i].range.upperBound }
            }
        }
        // Preserve short moves and labeled schedules on the full field path.
        let span = changes.count > 1 ? changes.map { ($0.0.range, $0.1.range) } : edits
        guard let first = span.first, let last = span.last,
              a.utf8[first.0.lowerBound..<last.0.upperBound].count > 2_048,
              b.utf8[first.1.lowerBound..<last.1.upperBound].count > 2_048,
              ReviewFields.independentSubstitutions(a, b, changes, nearSize: nearSize)
        else { return nil }
        return edits
    }

    /// k substitutions allow at most k skips per side. If every window
    /// forces a skip on the same side, cuts between windows divide that
    /// side into parts losing one token each. At the cuts its lead over the
    /// other side can increase by at most one. A step from 0 to 1 or -1
    /// to 0 skips nothing on the other side, forcing the changed token
    /// there to match at its own position or next door. Reject neighbors
    /// and the lead must stay zero from first to last cut. Each part then
    /// skips one pair, necessarily the two changed tokens.
    private static func isolatedSubstitutions(_ a: Substring, _ b: Substring) throws -> [ReviewFields.Pair]? {
        guard let windows = ReviewRegion.windows(a, b) else { return nil }
        let k = windows.count
        guard withinBudget(a, b, substitutions: k) else { return nil }
        var ids = [[UInt8]: Int]()
        var parts = [SparseWindow]()
        parts.reserveCapacity(windows.count)
        for (old, new) in windows {
            let x = try tokens(old, identifiers: &ids)
            let y = try tokens(new, identifiers: &ids)
            guard !x.isEmpty, x.count == y.count else { return nil }
            parts.append((old, new, x, y))
        }
        var changes = [(Token, Token)]()
        var nearSize = false
        var forceOld = true, forceNew = true
        for (old, new, x, y) in parts {
            let head = old.startIndex == a.startIndex && new.startIndex == b.startIndex
            let tail = old.endIndex == a.endIndex && new.endIndex == b.endIndex
            guard let i = x.indices.first(where: { x[$0].id != y[$0].id }) else {
                return try alignedRuns(a, b, parts)
            }
            guard i >= k || head, x.count - i > k || tail else { return nil }

            // Include whitespace in the proof, even though it has no token.
            let left = x[i], right = y[i]
            nearSize = nearSize || nearDimension(old[left.range], new[right.range])
            guard old[..<left.range.lowerBound].utf8.elementsEqual(new[..<right.range.lowerBound].utf8),
                  old[left.range.upperBound...].utf8.elementsEqual(new[right.range.upperBound...].utf8)
            else { return try alignedRuns(a, b, parts) }
            let neighbors = max(0, i - k)..<min(i + k + 1, x.count)
            func collides(_ j: Int) -> Bool { x[j].id == right.id || y[j].id == left.id }
            if neighbors.contains(where: collides) {
                try Task.checkCancellation()
                // Stay k tokens inside each internal cut so every feasible
                // match is visible. Never switch proof direction mid-draft.
                guard !(i > 0 && collides(i - 1) || i + 1 < x.count && collides(i + 1)),
                      old[left.range].allSatisfy(\.isLetter), new[right.range].allSatisfy(\.isLetter)
                else { return nil }
                let start = max(neighbors.lowerBound, head ? 0 : k)
                let end = min(neighbors.upperBound, tail ? x.count : x.count - k)
                forceOld = forceOld && mustSkip(x, y, core: start..<end, k: k)
                forceNew = forceNew && mustSkip(y, x, core: start..<end, k: k)
                guard forceOld || forceNew else { return nil }
            }
            changes.append((left, right))
        }
        try Task.checkCancellation()
        guard ReviewFields.independentSubstitutions(a, b, changes, nearSize: nearSize) else { return nil }
        return changes.map { ($0.0.range, $0.1.range) }
    }

    /// Trim identical edges first. For long drafts try sparse alignment before
    /// treating the entire middle as one rewrite. Keep the small LCS table
    /// for short, densely edited passages.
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
        let (cells, overflow) = rows.multipliedReportingOverflow(by: cols)
        let fitsTable = !overflow && cells <= alignmentBudget
        // Above a 128 KiB UInt16 table, try a short search first. If a table
        // is still affordable, limit the probe to 64 steps (2,144 diagonals)
        // so dense edits can fall back to the exact table at little extra cost.
        let aligned = try (overflow || cells > 65_536) && appendSparseMatches(
            a, b, start: start, rows: rows, cols: cols, limit: fitsTable ? 64 : 2 * groupLimit, to: &matches
        )
        if !aligned, fitsTable, rows > 0, cols > 0 {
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
        return (matches, !aligned && !fitsTable)
    }

    /// Bounded Myers search. Each row stores the furthest input position
    /// reached with d edits, indexed by the number of deletions. A word
    /// replacement costs one deletion and one insertion. No partial alignment
    /// escapes when either the trace or comparison budget runs out.
    private static func appendSparseMatches(
        _ a: [Token], _ b: [Token], start: Int, rows: Int, cols: Int, limit: Int, to matches: inout [(Int, Int)]
    ) throws -> Bool {
        guard abs(rows - cols) <= limit else { return false }
        // The common prefix has already been consumed. Row d has d + 1
        // entries, so even the longest trace takes about 1 MiB.
        var trace = [[0]]
        var budget = alignmentBudget

        func predecessor(_ column: Int, in previous: [Int]) -> Int {
            if column == 0 || (column < previous.count && previous[column] > previous[column - 1]) {
                return column // insert
            }
            return column - 1 // delete
        }

        for distance in 1...limit {
            try Task.checkCancellation()
            let previous = trace[distance - 1]
            var next = [Int](repeating: 0, count: distance + 1)
            for column in 0...distance {
                let prior = predecessor(column, in: previous)
                var x = previous[prior] + (column - prior)
                var y = x + distance - 2 * column
                while x < rows, y < cols {
                    guard budget > 0 else { return false }
                    budget -= 1
                    guard a[start + x].id == b[start + y].id else { break }
                    x += 1
                    y += 1
                }
                next[column] = x
                guard x == rows, y == cols else { continue }

                let offset = matches.count
                var cursor = column
                for row in trace.reversed() {
                    let parent = predecessor(cursor, in: row)
                    let oldX = row[parent], oldY = oldX + row.count - 1 - 2 * parent
                    while x > oldX, y > oldY {
                        x -= 1
                        y -= 1
                        matches.append((start + x, start + y))
                    }
                    x = oldX
                    y = oldY
                    cursor = parent
                }
                matches[offset...].reverse()
                return true
            }
            trace.append(next)
        }
        return false
    }
}
