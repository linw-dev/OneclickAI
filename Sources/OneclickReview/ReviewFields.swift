import Foundation

/// Resolve row and column boundaries around the token alignment. Every
/// additional anchor must name the same bytes in both input strings.
enum ReviewFields {
    typealias Pair = (Range<String.Index>, Range<String.Index>)

    struct Token {
        let id: Int
        let range: Range<String.Index>
    }

    /// Add separators in document order. If the values trade places,
    /// also replace any token matches that would cross those separators.
    static func boundaries(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        coarse: Bool, matches: inout [(Int, Int)]
    ) throws -> [Pair] {
        if coarse || before.count != after.count {
            guard let rows = try readingRows(a, b, before, after) else { return [] }
            matches.removeAll()
            return rows
        }
        guard before.count > 1 else { return [] }
        if matches.contains(where: { $0.0 != $0.1 }), try fixedValues(a, b, before, after) {
            matches = before.indices.compactMap { before[$0].id == after[$0].id ? ($0, $0) : nil }
        }
        // An exact exchange can move the separator to a different token
        // position, e.g. two numbered tasks of different lengths. A matching
        // separator may include the unchanged title of the second row.
        if let i = before.indices.first(where: { before[$0].id != after[$0].id }),
           let j = before.indices.last(where: { before[$0].id != after[$0].id }), i < j,
           a.utf8.count <= 1_024 || matches.contains(where: { $0.0 != $0.1 }) {
            let x = a[before[i].range.lowerBound..<before[j].range.upperBound]
            let y = b[after[i].range.lowerBound..<after[j].range.upperBound]
            // Text before or after a repeated separator can be part of
            // a URL, amount or code. Never cut inside either token.
            func wholeTokens(_ gap: Range<String.Index>, _ tokens: [Token]) -> Bool {
                let span = tokens[i...j]
                return span.contains { $0.range.upperBound == gap.lowerBound }
                    && span.contains { $0.range.lowerBound == gap.upperBound }
            }
            if let pair = exchangedPair(x, y),
               wholeTokens(pair.0, before), wholeTokens(pair.1, after) {
                matches.removeAll { (i...j).contains($0.0) }
                return [pair]
            }
        }

        var cuts = [Pair]()
        var offset = 0
        var swap: Bool?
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
                    if swap == nil { swap = try exchanged(a, b, before, after, matches) }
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

    /// With a column of measurements, “100 毫升” and “0.1 公升”
    /// need not have the same token count as the following row.
    /// A shared unit must not pull a number into an adjacent reading.
    private static func readingRows(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token]
    ) throws -> [Pair]? {
        func rows(_ text: Substring, _ tokens: [Token]) throws -> [Range<String.Index>]? {
            guard tokens.count > 1, let first = tokens.first,
                  ReviewDetails.isDigit(text.unicodeScalars[first.range.lowerBound])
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

    /// In "10, 20, 30" → "20, 30, 40", following a shared value
    /// into the next slot can turn a replacement into a deletion and
    /// an insertion. Require identical intervening text, byte by byte.
    private static func fixedValues(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token]
    ) throws -> Bool {
        func number(_ text: Substring, _ token: Token) -> Bool {
            let part = text[token.range]
            return ReviewDetails.numberEnd(part) == part.endIndex
        }
        var x = a.startIndex, y = b.startIndex
        var hasValue = false
        for i in before.indices {
            if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
            let first = before[i], second = after[i]
            if first.id == second.id { continue }
            if (number(a, first) && number(b, second)) || (isLink(a, first) && isLink(b, second)) {
                hasValue = true
            } else if !ReviewDetails.isEnglishMonth(a[first.range]) || !ReviewDetails.isEnglishMonth(b[second.range]) {
                return false
            }
            guard a[x..<first.range.lowerBound].utf8.elementsEqual(b[y..<second.range.lowerBound].utf8)
            else { return false }
            x = first.range.upperBound
            y = second.range.upperBound
        }
        return hasValue && a[x...].utf8.elementsEqual(b[y...].utf8)
    }

    /// Recognize X + separator + Y and Y + separator + X. Compare
    /// both fields and the entire intervening text by exact bytes.
    private static func exchangedPair(
        _ a: Substring, _ b: Substring
    ) -> Pair? {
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

    private static func delimiter(_ c: Character) -> Bool { c.isNewline || c == "\t" }

    // Tabs can be either separators or spacing inside “AM\t9:00”
    // and “12\tkg”. Ignore unrelated digits in a label or notes.
    private static func betweenValues(_ i: Int, in text: Substring, tokens: [Token]) -> Bool {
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

    private static func rowPair(_ text: Substring, _ tokens: [Token], _ i: Int) -> Bool {
        let left = text.base[..<tokens[i - 1].range.lowerBound].last
        let right = text.base[tokens[i].range.upperBound...].first
        return (left.map(delimiter) ?? true) && (right.map(delimiter) ?? true)
    }

    private static func isLink(_ text: Substring, _ token: Token) -> Bool {
        let start = text.utf8[token.range.lowerBound]
        return (start == 104 || start == 72) && ReviewDetails.linkEnd(text[token.range]) == token.range.upperBound
    }

    // Prefer row-local pairing only when displaced matches really
    // trade places, or the two drafts are a permutation of one another.
    private static func exchanged(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token], _ matches: [(Int, Int)]
    ) throws -> Bool {
        if matches.allSatisfy({ x, y in
            x == y || before[y].id == after[x].id || before[x].id == after[x].id || before[y].id == after[y].id
                || (abs(x - y) == 1 && rowPair(a, before, max(x, y)) && rowPair(b, after, max(x, y)))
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
}
