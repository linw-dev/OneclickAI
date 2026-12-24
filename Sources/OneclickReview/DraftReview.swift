import Foundation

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
            offset = NSMaxRange(range)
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
        guard supported(input, result) else { return nil }
        try Task.checkCancellation()
        guard var (old, new) = ReviewRegion.changed(input, result) else {
            try Task.checkCancellation()
            return DraftReview(edits: [], grouped: false, unchanged: [input[...]])
        }
        var coarse = false
        typealias Change = (Range<String.Index>, Range<String.Index>, ReviewDetails)
        var ranges = [Change]()
        // Retain the original budget signal even when nearby edits coalesce.
        var rawCount = 0
        func visit(_ oldRange: Range<String.Index>, _ newRange: Range<String.Index>) {
            guard !oldRange.isEmpty || !newRange.isEmpty else { return }
            var original = input[oldRange], proposed = result[newRange]
            guard !original.utf8.elementsEqual(proposed.utf8) else { return }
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
            rawCount += 1
            var change: Change = (original.startIndex..<original.endIndex, proposed.startIndex..<proposed.endIndex, details)
            // A shared 午, $ or ° can separate changes to the same value.
            // Reunite them before a group boundary can split the pair.
            if !coarse, let prior = ranges.last, details.contains(.number) || prior.2.contains(.number) {
                let earlier = input[prior.0], later = result[prior.1]
                if let (a, b) = fieldStarts(original, proposed, after: earlier, later) {
                    while let part = ranges.last, part.0.upperBound > a || part.1.upperBound > b {
                        ranges.removeLast()
                        change = (part.0.lowerBound..<original.endIndex, part.1.lowerBound..<proposed.endIndex,
                                  change.2.union(part.2))
                    }
                } else if details.contains(.number)
                    ? joinsPrice(original, proposed, after: earlier, later)
                    : ReviewDetails.bindsUnit(original, to: earlier) && ReviewDetails.bindsUnit(proposed, to: later) {
                    ranges.removeLast()
                    change = (prior.0.lowerBound..<original.endIndex, prior.1.lowerBound..<proposed.endIndex,
                              change.2.union(prior.2))
                }
            }
            ranges.append(change)
        }
        if min(old.utf8.count, new.utf8.count) >= 4_096,
           let substitutions = try isolatedSubstitutions(old, new) {
            for (x, y) in substitutions {
                visit(x.range, y.range)
            }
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
            var cuts: ArraySlice<(Range<String.Index>, Range<String.Index>)> = []
            if coarse || before.count != after.count, let rows = try readingRows(old, new, before, after) {
                cuts = rows[...]
                alignment.matches.removeAll()
            } else if !coarse {
                cuts = try boundaries(old, new, before, after, &alignment.matches)[...]
            }
            for (offset, (i, j)) in alignment.matches.enumerated() {
                if offset.isMultiple(of: 1_024) { try Task.checkCancellation() }
                let x = before[i].range, y = after[j].range
                while let (a, b) = cuts.first, a.upperBound <= x.lowerBound, b.upperBound <= y.lowerBound {
                    anchor(a, b)
                    cuts.removeFirst()
                }
                anchor(x, y)
            }
            for (a, b) in cuts { anchor(a, b) }
            visit(left..<old.endIndex, right..<new.endIndex)
        }
        try Task.checkCancellation()

        // Bound UI work even if every line in a paste has a spacing change.
        let size = max(1, (ranges.count + groupLimit - 1) / groupLimit)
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

    // The same currency symbol or code can anchor two otherwise separate
    // edits to the sign and the digits. Join only existing decisions.
    private static func joinsPrice(
        _ old: Substring, _ new: Substring, after left: Substring, _ right: Substring
    ) -> Bool {
        func endsInSign(_ slice: Substring) -> Bool {
            guard let sign = slice.last, sign == "+" || sign == "-" || sign == "−" else { return false }
            let index = slice.index(before: slice.endIndex)
            guard let prior = slice.base[..<index].last else { return true }
            // Exclude operators after an identifier, a number or a closing bracket.
            if prior.isNumber || prior == ")" || prior == "]" || prior == "_" { return false }
            return !prior.isLetter || (prior.unicodeScalars.first?.value ?? 0) >= 0x2000
        }
        // Unchanged text between decisions is identical in both drafts.
        var unit = old.base[left.endIndex..<old.startIndex]
        // A shared currency suffix can separate the label from the
        // amount in either “US$ 12” or “美元 12”.
        guard unit.utf8.count <= 7, let first = unit.first,
              first == "$" || first == "元" || first == "币" || first == "幣" || endsInSign(left) || endsInSign(right),
              let a = ReviewDetails.dropLeadingSpace(old).unicodeScalars.first,
              let b = ReviewDetails.dropLeadingSpace(new).unicodeScalars.first,
              ReviewDetails.isDigit(a), ReviewDetails.isDigit(b) else { return false }
        if first == "元" || first == "币" || first == "幣" {
            guard unit.dropFirst().allSatisfy({ $0.isWhitespace && !$0.isNewline }) else { return false }
            func currency(_ part: Substring) -> Bool {
                ReviewDetails.endsInCurrency(part.base[...part.endIndex])
            }
            return currency(left) && currency(right)
        }
        if unit.last == " " || unit.last == "\u{a0}" || unit.last == "\u{202f}" { unit.removeLast() }
        // A shared $ also separates changes to a regional label and an
        // amount, including insertion or removal of the label.
        func dollarLabel(_ part: Substring) -> Bool {
            if part.isEmpty { return true }
            let tail = part.suffix(3)
            let last = tail.lastIndex { !$0.isASCII || !$0.isUppercase }
            if let last {
                let c = tail[last]
                if c.isASCII && (c.isLetter || c.isNumber || c == "_") { return false }
                if (c == "+" || c == "-" || c == "−") && !endsInSign(tail[...last]) { return false }
            }
            let label = last.map { tail[tail.index(after: $0)...] } ?? tail
            return ["US", "CA", "AU", "NZ", "HK", "SG", "TW", "NT", "MX", "A", "C", "R", "S"].contains(label)
        }
        if first == "$", unit.dropFirst().allSatisfy({ $0.isWhitespace && !$0.isNewline }),
           dollarLabel(left), dollarLabel(right) { return true }
        guard endsInSign(left) || endsInSign(right) else { return false }
        if unit.unicodeScalars.count == 1, unit.unicodeScalars.first?.properties.generalCategory == .currencySymbol {
            return true
        }
        let dollars = unit.last == "$"
        if dollars { unit.removeLast() }
        guard (1...3).contains(unit.utf8.count), unit.utf8.allSatisfy({ (65...90).contains($0) }) else { return false }
        return dollars || (unit.utf8.count == 3 && ReviewDetails.currencyCodes.contains(String(unit)))
    }

    /// Bind fields only if both drafts contain the same kind of value.
    private static func fieldStarts(
        _ old: Substring, _ new: Substring, after left: Substring, _ right: Substring
    ) -> (String.Index, String.Index)? {
        guard let a = ReviewDetails.field(old), let b = ReviewDetails.field(new) else { return nil }
        switch (a, b) {
        case let (.date(x), .date(y)):
            guard left.endIndex >= x, right.endIndex >= y else { return nil }
            return (x, y)
        case let (.clock(x), .clock(y)):
            func start(_ index: String.Index, in value: Substring, after prior: Substring) -> String.Index? {
                // A changed hour has already checked its day period.
                if prior.endIndex > index { return index }
                return dayPeriod(before: index, in: value.base) ?? (index < value.startIndex ? index : nil)
            }
            guard let first = start(x, in: old, after: left), let last = start(y, in: new, after: right) else { return nil }
            return (first, last)
        default: return nil
        }
    }

    private static func dayPeriod(before start: String.Index, in text: String) -> String.Index? {
        let head = text[..<start].suffix(12)
        guard let end = head.lastIndex(where: { !$0.isWhitespace || $0.isNewline }) else { return nil }
        let label = head[...end]
        let marker: Substring
        if ReviewDetails.isChinesePeriod(label.suffix(2)) {
            marker = label.suffix(2)
        } else {
            guard label.last == "." || label.last == "m" || label.last == "M" else { return nil }
            marker = label.suffix(label.last == "." ? 4 : 3)
            // Opening brackets and quotation marks can introduce a day period.
            if let prior = text[..<marker.startIndex].last, !prior.isWhitespace, prior != "\"", prior != "'" {
                guard prior.unicodeScalars.count == 1, let category = prior.unicodeScalars.first?.properties.generalCategory,
                      category == .openPunctuation || category == .initialPunctuation else { return nil }
            }
            switch marker.lowercased() {
            case "a.m.", "p.m.", "a.m", "p.m": break
            default: return nil
            }
        }
        // In "9:00 a.m. 11:00", the period belongs to the first clock.
        let prefix = text[..<marker.startIndex].suffix(12)
        if let end = prefix.lastIndex(where: { !$0.isWhitespace || $0.isNewline || $0 == "\t" }),
           let colon = prefix[...end].suffix(3).first, colon == ":" || colon == "：",
           prefix[...end].suffix(2).allSatisfy(\.isNumber) { return nil }
        return marker.startIndex
    }

    // CRLF is one newline. The remaining scalars counted by isNewline
    // are ASCII, U+0085, U+2028 and U+2029.
    private static func lineBreaks(_ text: Substring) -> Int {
        text.utf8.withContiguousStorageIfAvailable { bytes in
            // The UTF-8 view is well formed, so 2- and 3-byte leading
            // bytes always have the indicated continuation bytes.
            var lines = 0, offset = 0
            let raw = UnsafeRawBufferPointer(bytes)
            // The high bit is set in each zero byte. Clearing the high
            // bits before adding 127 prevents carries into adjacent bytes.
            func zero(_ x: UInt64) -> UInt64 {
                let low: UInt64 = 0x7f7f_7f7f_7f7f_7f7f
                return ~(((x & low) &+ low) | x | low)
            }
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
                let ascii = zero(even ^ (10 * ones)) | zero(even ^ (12 * ones))
                let crlf = zero((a ^ (13 * ones)) | (b ^ (10 * ones)))
                let nel = zero((a ^ (0xc2 * ones)) | (b ^ (0x85 * ones)))
                let separator = zero((a ^ (0xe2 * ones)) | (b ^ (0x80 * ones)) | ((c | ones) ^ (0xa9 * ones)))
                lines += ((ascii & ~crlf) | nel | separator).nonzeroBitCount
                offset += 8
            }
            for i in offset..<bytes.count {
                switch bytes[i] {
                case 10...12: lines += 1
                case 13: if i + 1 == bytes.count || bytes[i + 1] != 10 { lines += 1 }
                case 0xc2 where bytes[i + 1] == 0x85: lines += 1
                case 0xe2 where bytes[i + 1] == 0x80 && (bytes[i + 2] == 0xa8 || bytes[i + 2] == 0xa9): lines += 1
                default: break
                }
            }
            return lines
        } ?? text.lazy.filter(\.isNewline).count
    }

    private struct Token {
        let id: Int
        let range: Range<String.Index>
    }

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
        func isWord(_ character: Character) -> Bool {
            guard let scalar = character.unicodeScalars.first, scalar.value < 0x2000 else { return false }
            return character.isLetter || character.isNumber || character == "_"
        }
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
            case 58: // T14:30
                guard word.count == 3, word.first == 84,
                      word.dropFirst().allSatisfy({ (48...57).contains($0) }) else { return end }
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
                if isWord(character) {
                    while cursor < text.endIndex && isWord(text[cursor]) { cursor = text.index(after: cursor) }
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

    /// With a column of measurements, “100 毫升” and “0.1 公升”
    /// need not have the same token count as the following row.
    /// A shared unit must not pull a number into an adjacent reading.
    private static func readingRows(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token]
    ) throws -> [(Range<String.Index>, Range<String.Index>)]? {
        func rows(_ text: Substring, _ tokens: [Token]) throws -> [Range<String.Index>]? {
            guard tokens.count > 1, let first = tokens.first,
                  text.unicodeScalars[first.range.lowerBound].properties.numericType == .decimal
            else { return nil }
            var separators = [Range<String.Index>]()
            var start = 0
            for i in 1...tokens.count {
                if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
                guard i - start <= 5 else { return nil }
                let end = tokens[i - 1].range.upperBound
                if i < tokens.count {
                    let gap = end..<tokens[i].range.lowerBound
                    if !text[gap].contains(where: \.isNewline) { continue }
                    separators.append(gap)
                }
                let value = text[tokens[start].range.lowerBound..<end]
                guard let number = ReviewDetails.numberEnd(value) else { return nil }
                let unit = ReviewDetails.dropLeadingSpace(value[number...])
                guard unit.utf8.count <= 12, unit.allSatisfy({ $0.isLetter || $0 == "°" || $0 == "/" }) else { return nil }
                start = i
            }
            return separators.isEmpty ? nil : separators
        }
        guard let old = try rows(a, before), let new = try rows(b, after), old.count == new.count else { return nil }
        let pairs = Array(zip(old, new))
        return pairs.allSatisfy { a[$0].utf8.elementsEqual(b[$1].utf8) } ? pairs : nil
    }

    /// Recognize X + separator + Y and Y + separator + X. Compare
    /// both fields and the entire intervening text by exact bytes.
    private static func exchangedPair(
        _ a: Substring, _ b: Substring
    ) -> (Range<String.Index>, Range<String.Index>)? {
        guard a.utf8.count == b.utf8.count else { return nil }
        func head(_ text: Substring) -> Substring? {
            guard let end = text.firstIndex(where: { $0.isNewline || $0 == "\t" || "，；|｜;至".contains($0) }),
                  let last = text[..<end].lastIndex(where: { !$0.isWhitespace }) else { return nil }
            if text[end] == "至" && text.index(after: last) == end { return nil }
            return text[...last]
        }
        guard let x = head(a), let y = head(b), x.utf8.count + y.utf8.count < a.utf8.count,
              a.utf8.suffix(y.utf8.count).elementsEqual(y.utf8),
              b.utf8.suffix(x.utf8.count).elementsEqual(x.utf8),
              let p = String.Index(a.utf8.index(a.endIndex, offsetBy: -y.utf8.count), within: a.base),
              let q = String.Index(b.utf8.index(b.endIndex, offsetBy: -x.utf8.count), within: b.base)
        else { return nil }
        let left = x.endIndex..<p, right = y.endIndex..<q
        return a[left].utf8.elementsEqual(b[right].utf8) ? (left, right) : nil
    }

    /// Two equal columns can otherwise align with their neighbors when the
    /// values trade places. A reflow moves the separator to a different
    /// token index, so it retains the ordinary alignment.
    private static func boundaries(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token], _ matches: inout [(Int, Int)]
    ) throws -> [(Range<String.Index>, Range<String.Index>)] {
        guard before.count == after.count, before.count > 1 else { return [] }
        // An exact exchange can move the separator to a different token
        // position, e.g. two numbered tasks of different lengths. A matching
        // separator may include the unchanged title of the second row.
        if let i = before.indices.first(where: { before[$0].id != after[$0].id }),
           let j = before.indices.last(where: { before[$0].id != after[$0].id }), i < j,
           a.utf8.count <= 1_024 || matches.contains(where: { $0.0 != $0.1 }) {
            let x = a[before[i].range.lowerBound..<before[j].range.upperBound]
            let y = b[after[i].range.lowerBound..<after[j].range.upperBound]
            if let pair = exchangedPair(x, y) {
                matches.removeAll { (i...j).contains($0.0) }
                return [pair]
            }
        }
        func delimiter(_ c: Character) -> Bool { c.isNewline || c == "\t" }
        // Tabs can be either separators or spacing inside “AM\t9:00”
        // and “12\tkg”. Ignore unrelated digits in a label or notes.
        func betweenValues(_ i: Int, in text: Substring, tokens: [Token]) -> Bool {
            let x = tokens[i - 1].range, y = tokens[i].range
            if (48...57).contains(text.utf8[x.lowerBound]), (48...57).contains(text.utf8[y.lowerBound]) { return true }
            let head = text.base[..<x.upperBound].suffix(32)
            let field = head.lastIndex(where: delimiter).map { head[head.index(after: $0)...] } ?? head
            let next = text.base[y.lowerBound...].prefix(32).prefix { !delimiter($0) }
            let first = ReviewDetails.inChange(field), second = ReviewDetails.inChange(next)
            if first.contains(.link) || second.contains(.link) { return true }
            let previous = text[x], following = text[y]
            func clock(_ t: Substring) -> Bool {
                t.first?.isNumber == true && t.prefix(3).contains { $0 == ":" || $0 == "：" }
            }
            func timeLabel(_ t: Substring) -> Bool {
                if ReviewDetails.isChinesePeriod(t) { return true }
                guard t.utf8.count <= 4 else { return false }
                switch t.lowercased() {
                case "a.m.", "p.m.", "a.m", "p.m", "am", "pm", "utc", "gmt", "cet", "cest",
                     "est", "edt", "cst", "cdt", "pst", "pdt": return true
                default: return false
                }
            }
            if clock(following) {
                let words = field.split(whereSeparator: \.isWhitespace)
                guard let label = words.last, timeLabel(label) || ReviewDetails.isChinesePeriod(label.suffix(2))
                else { return true }
                return words.count > 1 && clock(words[words.count - 2])
            }
            if clock(previous) {
                let label = next.prefix { !$0.isWhitespace }
                return !timeLabel(label) || clock(ReviewDetails.dropLeadingSpace(next[label.endIndex...]))
            }
            if first.isEmpty || second.isEmpty { return first.isEmpty == second.isEmpty }
            func startsAmount(_ t: Substring) -> Bool {
                let sign = t.first == "-" || t.first == "+" || t.first == "−"
                return (sign ? t.dropFirst() : t).unicodeScalars.first.map(ReviewDetails.isDigit) == true
            }
            if startsAmount(following) {
                if previous.utf8.count <= 4 {
                    if previous.unicodeScalars.first?.properties.generalCategory == .currencySymbol { return false }
                    if previous.utf8.count == 3, ReviewDetails.currencyCodes.contains(String(previous)) { return false }
                }
                return !ReviewDetails.endsInCurrency(field)
            }
            guard startsAmount(previous) else { return true }
            // A second price or clock may start with a label of its own.
            let word = next.prefix { !$0.isWhitespace && (!$0.isPunctuation || $0 == ".") }
            return word.unicodeScalars.contains(where: ReviewDetails.isDigit)
                || startsAmount(ReviewDetails.dropLeadingSpace(next[word.endIndex...]))
        }
        func rowPair(_ text: Substring, _ tokens: [Token], _ i: Int) -> Bool {
            let left = text.base[..<tokens[i - 1].range.lowerBound].last
            let right = text.base[tokens[i].range.upperBound...].first
            return (left.map(delimiter) ?? true) && (right.map(delimiter) ?? true)
        }
        // Prefer row-local pairing only when displaced matches really
        // trade places, or the two drafts are a permutation of one another.
        func exchanged() throws -> Bool {
            if matches.allSatisfy({ x, y in
                x == y || before[y].id == after[x].id || before[x].id == after[x].id || before[y].id == after[y].id
                    || (abs(x - y) == 1 && rowPair(a, before, max(x,y)) && rowPair(b, after, max(x,y)))
            }) { return true }
            var counts = [Int: Int]()
            for i in before.indices {
                if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
                if before[i].id == after[i].id { continue }
                counts[before[i].id, default: 0] += 1
                counts[after[i].id, default: 0] -= 1
            }
            return counts.values.allSatisfy { $0 == 0 }
        }
        func isLink(_ text: Substring, _ token: Token) -> Bool {
            let start = text.utf8[token.range.lowerBound]
            return (start == 104 || start == 72) && ReviewDetails.linkEnd(text[token.range]) == token.range.upperBound
        }

        var cuts = [(Range<String.Index>, Range<String.Index>)]()
        var offset = 0, swap: Bool?
        for i in 1..<before.count {
            if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
            if before[i - 1].id == after[i - 1].id && before[i].id == after[i].id { continue }
            let left = before[i - 1].range.upperBound..<before[i].range.lowerBound
            let right = after[i - 1].range.upperBound..<after[i].range.lowerBound
            guard !left.isEmpty, !right.isEmpty else { continue }
            let gap = a[left]
            guard gap.utf8.elementsEqual(b[right].utf8) else { continue }
            if !gap.contains(where: \.isNewline) {
                if gap.contains("\t") {
                    guard betweenValues(i, in: a, tokens: before), betweenValues(i, in: b, tokens: after)
                    else { continue }
                } else {
                    // Ordinary spaces are a boundary only between complete URLs.
                    guard isLink(a, before[i - 1]), isLink(a, before[i]),
                          isLink(b, after[i - 1]), isLink(b, after[i]) else { continue }
                }
            }
            // If a shared token moves across a line break, respect the
            // alignment unless the contents were simply exchanged. Then
            // match in place to preserve unchanged row numbers and labels.
            if swap != true {
                while offset < matches.count, max(matches[offset].0, matches[offset].1) < i { offset += 1 }
                if offset < matches.count, min(matches[offset].0, matches[offset].1) < i {
                    if swap == nil { swap = try exchanged() }
                    guard swap == true else { continue }
                }
            }
            cuts.append((left, right))
        }
        if swap == true {
            matches = before.indices.compactMap { before[$0].id == after[$0].id ? ($0, $0) : nil }
        }
        return cuts
    }

    /// If k single-token substitutions explain both drafts, no optimal
    /// alignment can shift a token more than k places. Reject the shortcut
    /// if either changed token has a possible match within that distance.
    /// All other tokens are then forced to match in order.
    private static func isolatedSubstitutions(_ a: Substring, _ b: Substring) throws -> [(Token, Token)]? {
        guard let windows = ReviewRegion.windows(a, b) else { return nil }
        let k = windows.count
        // Myers can reach distance 2k on at most 4k + 1 diagonals, moving
        // forward on each. Keep even that upper bound within the original
        // comparison budget. Each token uses at least one UTF-16 code unit.
        let limit = alignmentBudget / (4 * k + 1)
        guard min(a.utf8.count, b.utf8.count) <= limit || utf16Length(a) <= limit else { return nil }
        var ids = [[UInt8]: Int]()
        var changes = [(Token, Token)]()
        for (old, new) in windows {
            let x = try tokens(old, identifiers: &ids)
            let y = try tokens(new, identifiers: &ids)
            guard x.count == y.count, let i = x.indices.first(where: { x[$0].id != y[$0].id }),
                  i >= k || (old.startIndex == a.startIndex && new.startIndex == b.startIndex),
                  x.count - i > k || (old.endIndex == a.endIndex && new.endIndex == b.endIndex)
            else { return nil }

            // Include whitespace in the proof, even though it has no token.
            let left = x[i], right = y[i]
            guard old[..<left.range.lowerBound].utf8.elementsEqual(new[..<right.range.lowerBound].utf8),
                  old[left.range.upperBound...].utf8.elementsEqual(new[right.range.upperBound...].utf8)
            else { return nil }
            let neighbors = max(0, i - k)..<min(i + k + 1, x.count)
            guard !neighbors.contains(where: { x[$0].id == right.id || y[$0].id == left.id }) else { return nil }
            changes.append((left, right))
        }
        return changes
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
