/// Resolve row and column boundaries around the token alignment. Every
/// additional anchor must name the same bytes in both input strings.
enum ReviewFields {
    typealias Pair = (Range<String.Index>, Range<String.Index>)

    struct Token {
        let id: Int
        let range: Range<String.Index>
    }

    private static let moveByteLimit = 256
    private static let sizeTokenLimit = DraftReview.groupLimit * 2

    /// Unique token matches can still be regrouped around values. Keep
    /// short moves, labeled rows and possible dimension changes on the
    /// full field path, including in other changed windows.
    static func independentSubstitutions(
        _ a: Substring, _ b: Substring, _ changes: [(Token, Token)], nearSize: Bool
    ) -> Bool {
        // Windows with only a spacing change have no token substitutions.
        guard let first = changes.first, let last = changes.last else { return !nearSize }
        let start = first.0.range.lowerBound, end = last.0.range.upperBound
        guard !mayHaveRows(a, from: start, to: end) else { return false }
        if hasMoveCue(a.utf8[start..<end]),
           hasMoveCue(b.utf8[first.1.range.lowerBound..<last.1.range.upperBound]) {
            // A move needs at least one matching value. A number contains
            // a decimal digit and every link has a colon and a slash.
            // If none can occur in the identical gaps, only the changed
            // tokens can provide that pair. Include URL punctuation rules.
            var cursor = start
            for (old, _) in changes {
                let gap = a[cursor..<old.range.lowerBound]
                if gap.unicodeScalars.contains(where: ReviewDetails.isDigit) ||
                    gap.utf8.contains(58) && gap.utf8.contains(47) { return false }
                if number(a, old) || isLink(a, old),
                   changes.contains(where: { sameFact(a, old, b, $0.1) }) { return false }
                cursor = old.range.upperBound
            }
        }
        // Both paths align equal token counts here. Above sizeTokenLimit
        // the full pass also skips sizeBoundaries, even for a real size.
        return !nearSize || exceedsSizeLimit(a)
    }

    private static func hasMoveCue(_ bytes: Substring.UTF8View) -> Bool {
        bytes.count <= moveByteLimit && bytes.contains(where: { $0 == 58 || $0 == 36 || $0 == 45 || $0 >= 128 })
    }

    // A separator like "by" is common in ordinary text. When in doubt,
    // count a lower bound in a short prefix. A visible ASCII byte after
    // a plain space starts a token. Check the preceding byte too so the
    // space cannot belong to a larger grapheme. A miss keeps the fallback.
    private static func exceedsSizeLimit(_ text: Substring) -> Bool {
        text.utf8.withContiguousStorageIfAvailable { bytes in
            var count = 0
            for i in bytes.indices.prefix(16_384).dropFirst(2)
                where bytes[i - 1] == 32 && bytes[i - 2] < 128 && (33...126).contains(bytes[i]) {
                count += 1
                if count > sizeTokenLimit { return true }
            }
            return false
        } ?? false
    }

    /// Add separators in document order. If the values trade places,
    /// also replace any token matches that would cross those separators.
    static func boundaries(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        coarse: Bool, matches: inout [(Int, Int)], moved: inout [Pair]
    ) throws -> [Pair] {
        if !coarse { alignReadingNumbers(a, b, before, after, matches: &matches) }
        var paired = false
        var cuts = try fieldBoundaries(a, b, before, after, coarse: coarse,
                                       matches: &matches, moved: &moved, paired: &paired)
        // A common prefix and suffix can leave just a clock and two
        // words from two changed slots. Require a shared complete HH:mm
        // before asking the full task verifier to reconsider that move.
        func clippedClock() -> Bool {
            guard before.count == 3, after.count == 3, !moved.isEmpty,
                  a.startIndex > a.base.startIndex, a.endIndex < a.base.endIndex,
                  b.startIndex > b.base.startIndex, b.endIndex < b.base.endIndex else { return false }
            return before.contains { token in
                let stamp = a[token.range]
                guard stamp.utf8.count == 5, after.contains(where: { $0.id == token.id }) else { return false }
                var clock = ReviewDetails.Clock(rest: stamp)
                return clock.time(short: false) && clock.rest.isEmpty
            }
        }
        if !coarse, !paired, !matches.isEmpty, min(before.count, after.count) >= 4 || clippedClock() {
            try taskAnchors(a, b, before, after, matches: &matches, cuts: &cuts, moved: &moved)
        }
        return cuts
    }

    private static func fieldBoundaries(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        coarse: Bool, matches: inout [(Int, Int)], moved: inout [Pair], paired: inout Bool
    ) throws -> [Pair] {
        let limit = min(before.count, after.count)
        if !coarse, limit > 1, max(before.count, after.count) <= sizeTokenLimit {
            if let gaps = sizeBoundaries(a, b, before, after, matches: &matches) { return gaps }
            if let gaps = percentageColumns(a, b, before, after) {
                matches.removeAll()
                return gaps
            }
        }
        if !coarse, limit > 1,
           let first = (0..<limit).first(where: { before[$0].id != after[$0].id }) {
            var shared = 0
            while shared + first + 1 < limit &&
                    before[before.count - shared - 1].id == after[after.count - shared - 1].id {
                shared += 1
            }
            if limit >= 4, let rows = try fixedRows(a, b, before, after, first: first, shared: shared) {
                matches.removeAll()
                return rows
            }
            // A final exclamation or question mark can also appear
            // between two new sentences. If the last word changed,
            // avoid anchoring a deletion on one side of that stop
            // and an insertion on the other.
            if shared == 0, let (x, y) = matches.last, (x + 1 == before.count) != (y + 1 == after.count),
               x > first, y > first, let endA = before.last, let endB = after.last {
                func stop(_ value: Substring) -> Bool {
                    value.utf8.count <= 3 && value.count == 1 && value.first.map { ".!?。！？".contains($0) } == true
                }
                let previous = matches.count > 1 ? matches[matches.count - 2] : (-1, -1)
                let tail = x + 1 == before.count ? b[after[y].range.upperBound...] : a[before[x].range.upperBound...]
                let changed = x + 1 == before.count ? x > previous.0 + 1 : y > previous.1 + 1
                if changed, tail.first?.isWhitespace == true,
                   stop(a[endA.range]), stop(b[endB.range]) {
                    matches.removeLast()
                }
            }
            let left = before[first..<(before.count - shared)]
            let right = after[first..<(after.count - shared)]
            let exchange = left.count == right.count &&
                (a.utf8.count <= 1_024 || matches.contains(where: { $0.0 != $0.1 }))
                ? exchangedPair(a, b, left, right) : nil
            // When the intervening text contains a fixed time or list
            // number, it belongs to the row, not to the moving task.
            if exchange?.hasLabel != true, !matches.isEmpty,
               movedValue(a, b, left, right, matches: &matches, moved: &moved) { return [] }
            if let exchange {
                // The two terms already have a stable separator.
                paired = true
                matches.removeAll { left.indices.contains($0.0) }
                return [exchange.gap]
            }
        }
        if !coarse, let cuts = repeatedReadings(a, b, before, after, matches: &matches, moved: &moved) { return cuts }
        if let rows = try readingRows(a, b, before, after, coarse: coarse) {
            matches.removeAll()
            return rows
        }
        guard !coarse, limit > 1 else { return [] }
        if before.count != after.count {
            return try parallelRows(a, b, before, after, matches)
        }
        let displaced = matches.contains { $0.0 != $0.1 }
        if displaced, try fixedValues(a, b, before, after) || alignedReadings(a, b, before, after, matches) {
            matches = before.indices.compactMap { before[$0].id == after[$0].id ? ($0, $0) : nil }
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
            let separateClock = before[i - 1].id != after[i - 1].id
                && ReviewDetails.clockFollowsNumber(gap) && ReviewDetails.clockFollowsNumber(b[right])
            if !separateClock && !gap.contains(where: \.isNewline) {
                if gap.contains("\t") {
                    guard betweenValues(i, in: a, tokens: before), betweenValues(i, in: b, tokens: after)
                    else { continue }
                } else {
                    // Otherwise only complete URLs qualify across spaces.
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
        } else if cuts.isEmpty && (displaced || limit <= DraftReview.groupLimit) {
            return try parallelRows(a, b, before, after, matches)
        }
        return cuts
    }

    // A change in the number of words should not tie a counter to
    // the next paragraph. Pair identical line breaks only inside an
    // unmatched span, never across an aligned word or moved value.
    private static func parallelRows(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token], _ matches: [(Int, Int)]
    ) throws -> [Pair] {
        func breaks(_ text: Substring, _ words: [Token], _ span: Range<Int>) throws -> [Range<String.Index>] {
            var lines = [Range<String.Index>]()
            var clocks = [Range<String.Index>]()
            for i in span {
                if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
                let end = i + 1 < words.count ? words[i + 1].range.lowerBound : text.endIndex
                let gap = words[i].range.upperBound..<end
                guard !gap.isEmpty else { continue }
                if text[gap].contains(where: \.isNewline) { lines.append(gap) }
                else if lines.isEmpty && ReviewDetails.clockFollowsNumber(text[gap]) { clocks.append(gap) }
            }
            // Written hours can differ in token count (九点 → 十一点).
            // An optional clock must not displace a matching newline.
            return lines.isEmpty ? clocks : lines
        }
        var cuts = [Pair]()
        var x = 0, y = 0
        for i in 0...matches.count {
            if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
            let (p, q) = i == matches.count ? (before.count, after.count) : matches[i]
            if p > x, q > y, max(p - x, q - y) > 1 {
                let old = try breaks(a, before, x..<p)
                if !old.isEmpty {
                    let new = try breaks(b, after, y..<q)
                    if old.count == new.count && zip(old, new).allSatisfy({ a[$0].utf8.elementsEqual(b[$1].utf8) }) {
                        cuts.append(contentsOf: zip(old, new))
                    }
                }
            }
            x = p + 1
            y = q + 1
        }
        return cuts
    }

    // Ignore a final comma or period when checking whether a full
    // URL moved. Never change the actual bytes shown or retained.
    private static func sameFact(_ a: Substring, _ x: Token, _ b: Substring, _ y: Token) -> Bool {
        if x.id == y.id { return true }
        guard isLink(a, x), isLink(b, y) else { return false }
        func stem(_ url: Substring) -> Substring {
            url.last == "." || url.last == "," ? ReviewDetails.withoutLast(url) : url
        }
        return stem(a[x.range]).utf8.elementsEqual(stem(b[y.range]).utf8)
    }

    /// An unchanged time can move past a longer run of words, e.g.
    /// “at 09:00 in London” → “in London at 09:00”. Pair the deletion
    /// and insertion so neither the time nor the city is lost or repeated.
    private static func movedValue(
        _ a: Substring, _ b: Substring, _ before: ArraySlice<Token>, _ after: ArraySlice<Token>,
        matches: inout [(Int, Int)], moved: inout [Pair]
    ) -> Bool {
        // In a short sentence a clock, link, price or reference can
        // travel with another number. Only join if both drafts contain
        // the same values. A table or schedule can have two
        // independent entries of the same kind.
        func facts(_ text: Substring, _ tokens: ArraySlice<Token>) -> [Int]? {
            guard let first = tokens.first, let last = tokens.last else { return nil }
            let passage = text.utf8[first.range.lowerBound..<last.range.upperBound]
            guard hasMoveCue(passage) else { return nil }
            var primary: Int?, second: Int?
            for i in tokens.indices {
                let token = tokens[i]
                if number(text, token) {
                    var clock = ReviewDetails.Clock(rest: text[token.range])
                    let left = text.base[..<token.range.lowerBound].last
                    if left?.unicodeScalars.first?.properties.generalCategory != .currencySymbol,
                       !(clock.time(short: true) && clock.rest.isEmpty) {
                        guard second == nil else { return nil }
                        second = i
                        continue
                    }
                } else if !isLink(text, token) { continue }
                guard primary == nil else { return nil }
                primary = i
            }
            if let primary {
                if second != nil && text[first.range.lowerBound..<last.range.upperBound].contains(where: delimiter) {
                    return nil
                }
                return [primary, second].compactMap { $0 }
            }
            guard let i = second, text[tokens[i].range].first == "-",
                  text.base[..<tokens[i].range.lowerBound].last?.isUppercase == true else { return nil }
            return [i]
        }
        guard let old = facts(a, before), let new = facts(b, after), old.count == new.count else { return false }
        let pairs = zip(old, new)
        guard pairs.allSatisfy({ sameFact(a, before[$0.0], b, after[$0.1]) }) else { return false }
        // When a link and a PIN change order, either may have been
        // chosen as the alignment anchor. Mark both parts of the swap.
        let reversed = old.count == 2 && (old[0] < old[1]) != (new[0] < new[1])
        // Alignment may instead keep the clock in place and split the
        // city into two decisions. Join unique words that cross the
        // value in either direction as well.
        func positions(_ tokens: ArraySlice<Token>) -> [Int: Int] {
            Dictionary(tokens.indices.map { (tokens[$0].id, $0) }, uniquingKeysWith: { _, _ in -1 })
        }
        let left = positions(before), right = positions(after)
        for (x, y) in pairs {
            if x == y {
                // A fixed header such as “13:00” stays at the same position.
                func slot(_ text: Substring, _ tokens: ArraySlice<Token>) -> Int? {
                    guard let start = tokens.first?.range.lowerBound, let end = tokens.last?.range.upperBound,
                          text[start..<end].contains(where: delimiter) else { return nil }
                    return text[start..<tokens[x].range.lowerBound].filter(delimiter).count
                }
                if let i = slot(a, before), i == slot(b, after) { continue }
            }
            if matches.contains(where: { i, j in i < x && y < j || x < i && j < y }) {
                if reversed {
                    matches.removeAll { i, j in i < x && y < j || x < i && j < y }
                }
                moved.append((before[x].range, after[y].range))
            }
            for i in before.indices where i != x {
                let id = before[i].id
                guard left[id] == i, let j = right[id], j >= 0,
                      (i < x && y < j) || (x < i && j < y) else { continue }
                let word = a[before[i].range]
                guard word.utf8.count >= 3, word.first?.isLetter == true else { continue }
                if word.count == 1 {
                    // A lone ideograph can occur in unrelated words.
                    guard i + 1 < before.endIndex, j + 1 < after.endIndex,
                          before[i + 1].id == after[j + 1].id,
                          a[before[i + 1].range].first?.isLetter == true else { continue }
                }
                moved.append((before[i].range, after[j].range))
            }
        }
        return !moved.isEmpty
    }

    // The tokenizer has already consumed a complete number here.
    // A bare sign is a separate punctuation token.
    private static func number(_ text: Substring, _ token: Token) -> Bool {
        switch text.unicodeScalars[token.range.lowerBound] {
        case "+", "-", "−": return !text[token.range].dropFirst().isEmpty
        case let scalar: return ReviewDetails.isDigit(scalar)
        }
    }

    // A height can become a width, or recur in an adjacent column.
    // Fix the two ends of each explicitly labeled size before allowing
    // token matches. Only do so when both drafts agree on the order
    // of sizes and row or column breaks.
    private static func sizeBoundaries(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        matches: inout [(Int, Int)]
    ) -> [Pair]? {
        guard ReviewDetails.hasDimensionSeparator(a.utf8) else { return nil }
        struct Point {
            let gap: Range<String.Index>
            let column: Int?
            let inside: Bool
        }
        func points(_ text: Substring, _ tokens: [Token]) -> [Point] {
            var marks = [Point]()
            var resume = text.startIndex
            for i in tokens.indices {
                let start = tokens[i].range.lowerBound
                if start < resume { continue }
                if i > 0 {
                    let gap = tokens[i - 1].range.upperBound..<start
                    if text[gap].contains(where: delimiter) {
                        marks.append(Point(gap: gap, column: i, inside: false))
                    }
                }
                guard number(text, tokens[i]), text.base[..<start].last.map(ReviewDetails.isWord) != true,
                      let size = ReviewDetails.dimension(text[start...]) else { continue }
                resume = size.upperBound
                marks.append(Point(gap: start..<start, column: nil, inside: true))
                marks.append(Point(gap: resume..<resume, column: nil, inside: false))
            }
            return marks
        }
        let old = points(a, before)
        guard old.contains(where: \.inside) else { return nil }
        let new = points(b, after)
        // An unchanged URL, price or time can trade places with the
        // size. Separate deletion and insertion choices could omit
        // that fact or duplicate it. Keep a short move together when
        // the same surrounding values cross a size in the same order.
        func moved() -> Bool {
            guard max(a.utf8.count, b.utf8.count) <= 512 else { return false }
            func spans(_ marks: [Point]) -> [Range<String.Index>] {
                marks.indices.compactMap { i in
                    marks[i].inside ? marks[i].gap.lowerBound..<marks[i + 1].gap.lowerBound : nil
                }
            }
            let x = spans(old), y = spans(new)
            guard x.count == y.count else { return false }
            if x.count == 2 && (a[x[0]].utf8.elementsEqual(b[y[1]].utf8) ||
                                a[x[1]].utf8.elementsEqual(b[y[0]].utf8)),
               !a[x[0]].utf8.elementsEqual(b[y[0]].utf8), !a[x[1]].utf8.elementsEqual(b[y[1]].utf8) {
                return true
            }
            func outside(_ text: Substring, _ tokens: [Token], _ sizes: [Range<String.Index>]) -> ([Token], [Int]) {
                var slot = 0
                var values = [Token](), positions = [Int]()
                for word in tokens {
                    let start = word.range.lowerBound
                    while slot < sizes.count && start >= sizes[slot].upperBound { slot += 1 }
                    if slot < sizes.count && sizes[slot].contains(start) { continue }
                    if number(text, word) || isLink(text, word) {
                        values.append(word)
                        positions.append(slot)
                    }
                }
                return (values, positions)
            }
            let l = outside(a, before, x), r = outside(b, after, y)
            return l.1 != r.1 && l.0.count == r.0.count && zip(l.0, r.0).allSatisfy { sameFact(a, $0.0, b, $0.1) }
        }
        if moved() {
            let n = min(before.count, after.count)
            var prefix = 0, suffix = 0
            while prefix < n && before[prefix].id == after[prefix].id { prefix += 1 }
            while prefix + suffix < n && before[before.count - suffix - 1].id == after[after.count - suffix - 1].id {
                suffix += 1
            }
            matches.removeAll { $0.0 >= prefix && $0.0 < before.count - suffix }
            return []
        }
        guard old.count == new.count else { return nil }
        var changed = false
        var cuts = [Pair]()
        var inside = [false]
        for (x, y) in zip(old, new) {
            guard x.inside == y.inside, a[x.gap].utf8.elementsEqual(b[y.gap].utf8) else { return nil }
            if let i = x.column, let j = y.column,
               !a[x.gap].contains(where: \.isNewline) &&
                !(betweenValues(i, in: a, tokens: before) && betweenValues(j, in: b, tokens: after)) {
                continue
            }
            if inside.last == true, let (l, r) = cuts.last,
               !a[l.upperBound..<x.gap.lowerBound].utf8.elementsEqual(b[r.upperBound..<y.gap.lowerBound].utf8) {
                changed = true
            }
            cuts.append((x.gap, y.gap))
            inside.append(x.inside)
        }
        guard changed else { return nil }
        // Both token indices increase, so each cut is visited at
        // most once on either side. Never anchor inside a size.
        var left = 0, right = 0
        matches.removeAll { l, r in
            while left < cuts.count && before[l].range.lowerBound >= cuts[left].0.upperBound { left += 1 }
            while right < cuts.count && after[r].range.lowerBound >= cuts[right].1.upperBound { right += 1 }
            return inside[left] || left != right
        }
        return cuts
    }

    // An isolated % can align with the next amount's marker across a
    // formatting change (10% 15 % → 10 % 15 ‰). Respect the slots only
    // for complete values. Keep a changed word or price independent.
    private static func percentageColumns(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token]
    ) -> [Pair]? {
        func marked(_ text: Substring) -> Bool {
            text.utf8.contains(37) || (text.utf8.contains(0xe2) || text.utf8.contains(0xef)) &&
                text.unicodeScalars.contains(where: ReviewDetails.scaleScalar)
        }
        guard marked(a) || marked(b) else { return nil }
        func numbers(_ text: Substring, _ tokens: [Token]) -> [Substring] {
            tokens.compactMap { token in
                let part = text[token.range]
                if number(text, token) { return part }
                // A prefixed price such as US$10 is a single word token.
                guard part.utf8.count <= ReviewDetails.scaleTokenLimit, part.utf8.contains(36),
                      let dollar = part.firstIndex(of: "$"),
                      ReviewDetails.dollarPrefix(part[..<dollar]) else { return nil }
                let amount = part[part.index(after: dollar)...]
                return ReviewDetails.numberEnd(amount) == amount.endIndex ? amount : nil
            }
        }
        let left = numbers(a, before), right = numbers(b, after)
        guard left.count == right.count, !left.isEmpty else { return nil }
        // The shared edge of a long draft may stop between the first
        // number and its marker. Keep every cut within the active text.
        func clippedMark(_ text: Substring, _ first: Token) -> String.Index? {
            guard text.startIndex > text.base.startIndex, text.utf8[first.range].count <= 3,
                  ReviewDetails.scaleMark(text[first.range].first), let field = ReviewDetails.scaleToken(text[first.range]),
                  field.endIndex == first.range.upperBound,
                  ReviewDetails.dropTrailingSpace(ReviewDetails.withoutLast(field)).endIndex == text.startIndex
            else { return nil }
            return field.endIndex
        }
        // A changed separator can contain whitespace or one word.
        // Keep tabs and padding selectable without crossing line breaks.
        func separator(_ edge: Substring, outer: Bool = false) -> Bool {
            guard edge.utf8.count <= 48, outer || !edge.isEmpty else { return false }
            func gap(_ c: Character) -> Bool { c.isWhitespace && !c.isNewline }
            let text = edge.drop(while: gap)
            guard let end = text.lastIndex(where: { !gap($0) }) else { return true }
            let part = text[...end]
            return part.allSatisfy(\.isLetter) ||
                outer && part.count == 1 && part.first?.isPunctuation == true
        }
        let head = clippedMark(a, before[0]), other = clippedMark(b, after[0])
        var scaled = head != nil || other != nil
        guard scaled || left.count > 1 else { return nil }
        var first = !scaled
        var cuts = [Pair]()
        var u = head ?? a.startIndex, v = other ?? b.startIndex
        for (l, r) in zip(left, right) {
            guard let (x, y, hasScale) = ReviewDetails.scaleColumn(l, r),
                  u <= x.startIndex, v <= y.startIndex,
                  (x.endIndex > a.endIndex) == (y.endIndex > b.endIndex) else { return nil }
            scaled = scaled || hasScale
            let gap = a[u..<x.startIndex], other = b[v..<y.startIndex]
            if gap.utf8.elementsEqual(other.utf8) {
                guard first || (1...12).contains(gap.utf8.count) &&
                    gap.allSatisfy({ $0.isWhitespace || $0.isLetter || ",，;；|、".contains($0) ||
                        $0.unicodeScalars.first?.properties.generalCategory == .currencySymbol }) else { return nil }
                cuts.append((u..<x.startIndex, v..<y.startIndex))
            } else {
                guard separator(gap, outer: first), separator(other, outer: first) else { return nil }
                if !first { cuts.append((u..<u, v..<v)) }
                cuts.append((x.startIndex..<x.startIndex, y.startIndex..<y.startIndex))
            }
            first = false
            u = min(a.endIndex, x.endIndex)
            v = min(b.endIndex, y.endIndex)
        }
        guard scaled, a[u...].utf8.elementsEqual(b[v...].utf8) ||
                separator(a[u...], outer: true) && separator(b[v...], outer: true) else { return nil }
        cuts.append((u..<u, v..<v))
        return cuts
    }

    // A repeated unit such as 公升 can match across the line break
    // instead of the next quantity. Use the numbers only if every one
    // stays in order and both ends delimit the same complete column.
    private static func alignReadingNumbers(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token], matches: inout [(Int, Int)]
    ) {
        guard min(before.count, after.count) >= 3, max(before.count, after.count) <= sizeTokenLimit,
              matches.contains(where: { $0.0 != $0.1 }) else { return }
        let left = before.indices.filter { number(a, before[$0]) }
        let right = after.indices.filter { number(b, after[$0]) }
        guard left.count == right.count, zip(left, right).allSatisfy({ before[$0].id == after[$1].id }) else { return }

        // Find the first match crossing an otherwise stable number.
        var p = 0
        guard let skipped = left.indices.first(where: { k in
            let i = left[k], j = right[k]
            while p < matches.count, matches[p].0 < i && matches[p].1 < j { p += 1 }
            return p < matches.count && matches[p] != (i, j) && (matches[p].0 <= i || matches[p].1 <= j)
        }) else { return }

        // A date, version or clock cannot start a reading.
        func quantity(_ part: Substring) -> Bool {
            guard part.utf8.count <= 24 else { return false }
            var point = false
            for c in part where !c.isNumber {
                guard !point && c == "." else { return false }
                point = true
            }
            return true
        }
        func rows(_ n: Substring) -> (prior: Substring, gap: Character, end: String.Index)? {
            let head = n.base[..<n.startIndex]
            guard let gap = head.last, gap.isNewline, quantity(n) else { return nil }
            var end = n.endIndex
            while end < n.base.endIndex, !n.base[end].isNewline {
                n.base.formIndex(after: &end)
                if n.base.utf8[n.endIndex..<end].count > 16 { return nil }
            }
            guard ReviewDetails.isReadingUnit(n.base[n.endIndex..<end]) else { return nil }
            // A shared long prefix can hide the previous amount.
            let text = ReviewDetails.withoutLast(head)
            var start = text.endIndex
            while start > text.startIndex {
                let i = text.index(before: start)
                if text[i].isNewline { break }
                guard text.utf8[i...].count <= 40 else { return nil }
                start = i
            }
            guard let i = ReviewDetails.numberEnd(text[start...]), quantity(text[start..<i]),
                  ReviewDetails.isReadingUnit(text[i...]) else { return nil }
            return (text[start..<i], gap, end)
        }

        var anchors = [(Int, Int)]()
        var start: (String.Index, String.Index)?, end: (String.Index, String.Index)?
        for k in left.indices {
            if k > skipped + 1 && anchors.isEmpty { return }
            let (i, j) = (left[k], right[k])
            guard let x = rows(a[before[i].range]), let y = rows(b[after[j].range]),
                  x.gap.utf8.elementsEqual(y.gap.utf8), x.prior.utf8.elementsEqual(y.prior.utf8) else { continue }
            if let (p, q) = anchors.last {
                guard before[p].range.lowerBound == x.prior.startIndex,
                      after[q].range.lowerBound == y.prior.startIndex else { return }
            } else {
                let l = x.prior.startIndex, r = y.prior.startIndex
                start = (l, r)
                if l >= a.startIndex || r >= b.startIndex {
                    guard k > 0, before[left[k - 1]].range.lowerBound == l,
                          after[right[k - 1]].range.lowerBound == r else { return }
                    anchors.append((left[k - 1], right[k - 1]))
                }
            }
            anchors.append((i, j))
            end = (x.end, y.end)
        }

        // Never remove a match reaching into neighboring text.
        func boundary(_ x: String.Index, _ y: String.Index) -> Int? {
            guard let k = matches.firstIndex(where: { before[$0].range.lowerBound >= x || after[$1].range.lowerBound >= y })
            else { return matches.count }
            return before[matches[k].0].range.lowerBound >= x && after[matches[k].1].range.lowerBound >= y ? k : nil
        }
        guard let start, let end, anchors.contains(where: { $0.0 == left[skipped] }),
              let lo = boundary(start.0, start.1), let hi = boundary(end.0, end.1), lo < hi else { return }
        matches.replaceSubrange(lo..<hi, with: anchors)
    }

    /// With a column of measurements, “100 毫升” and “0.1 公升”
    /// need not have the same token count as the following row.
    /// A shared unit must not pull a number into an adjacent reading.
    private static func readingRows(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token], coarse: Bool
    ) throws -> [Pair]? {
        typealias Separator = (index: Int, gap: Range<String.Index>)
        func rows(_ text: Substring, _ tokens: [Token]) throws -> [Separator]? {
            guard tokens.count > 1, let first = tokens.first, number(text, first) else { return nil }
            var separators = [Separator]()
            var start = 0
            for i in 1...tokens.count {
                if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
                guard i - start <= 5 else { return nil }
                let end = tokens[i - 1].range.upperBound
                if i < tokens.count {
                    let gap = end..<tokens[i].range.lowerBound
                    if !text[gap].contains(where: delimiter) { continue }
                    separators.append((i, gap))
                }
                guard number(text, tokens[start]) else { return nil }
                let unit = ReviewDetails.dropLeadingSpace(text[tokens[start].range.upperBound..<end])
                guard unit.utf8.count <= 12, unit.allSatisfy({ $0.isLetter || $0 == "°" || $0 == "/" }) else { return nil }
                start = i
            }
            return separators.isEmpty ? nil : separators
        }
        guard let old = try rows(a, before) else { return nil }
        // If every separator is already at the same token index, keep
        // any finer edits the ordinary alignment can express.
        if !coarse, before.count == after.count, old.allSatisfy({ i, _ in
            b[after[i - 1].range.upperBound..<after[i].range.lowerBound].contains(where: delimiter)
        }) { return nil }
        guard let new = try rows(b, after), old.count == new.count else { return nil }
        let pairs = zip(old, new)
        guard pairs.allSatisfy({ a[$0.gap].utf8.elementsEqual(b[$1.gap].utf8) }) else { return nil }
        return pairs.map { ($0.gap, $1.gap) }
    }

    // A repeated number can cross the gap between two readings. A word
    // shared by the title and note can cross both readings, leaving one
    // choice that deletes both and another that duplicates them.
    private static func repeatedReadings(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        matches: inout [(Int, Int)], moved: inout [Pair]
    ) -> [Pair]? {
        guard min(before.count, after.count) >= 4, max(a.base.utf8.count, b.base.utf8.count) <= 256 else { return nil }
        struct Readings {
            let start: Int, middle: Int, last: Int
            let left: Substring, gap: Substring, right: Substring
            let leftKind: ReviewDetails.Reading, rightKind: ReviewDetails.Reading
            let leftNumber: Token, rightNumber: Token
            let preceding: Character?, following: Character?
        }
        func readings(_ text: Substring, _ tokens: [Token]) -> Readings? {
            let numbers = tokens.indices.filter { number(text, tokens[$0]) }
            guard numbers.count == 2 else { return nil }
            guard let one = ReviewDetails.reading(text[tokens[numbers[0]].range]),
                  let two = ReviewDetails.reading(text[tokens[numbers[1]].range]),
                  one.text.endIndex < two.text.startIndex,
                  let i = tokens.indices.first(where: { tokens[$0].range.lowerBound == one.text.startIndex }),
                  let j = tokens.indices.first(where: { tokens[$0].range.lowerBound == two.text.startIndex }),
                  let last = tokens.indices.first(where: { tokens[$0].range.upperBound == two.text.endIndex })
            else { return nil }
            let gap = text[one.text.endIndex..<two.text.startIndex]
            guard gap.allSatisfy({ ReviewDetails.space($0) || $0 == "\t" }) ||
                    gap.count == 1 && gap.first?.isNewline == true else { return nil }
            // In particular, 克服 and 磅礴 must not be cut after the first character.
            let head = text[..<one.text.startIndex], tail = text[two.text.endIndex...]
            guard head.last.map({ $0.isWhitespace || $0.isPunctuation }) != false,
                  tail.first.map({ $0.isWhitespace || $0.isPunctuation }) != false,
                  !head.dropLast().contains(where: delimiter), !tail.dropFirst().contains(where: delimiter),
                  ReviewDetails.inChange(head).isEmpty, ReviewDetails.inChange(tail).isEmpty else { return nil }
            // A matching tab or line ending may bound this pair. Do not
            // realign across additional rows or changes to the column layout.
            func boundary(_ c: Character?) -> Character? {
                guard let c, delimiter(c) else { return nil }
                return c
            }
            return Readings(start: i, middle: j, last: last, left: one.text, gap: gap, right: two.text,
                            leftKind: one.kind, rightKind: two.kind,
                            leftNumber: tokens[numbers[0]], rightNumber: tokens[numbers[1]],
                            preceding: boundary(head.last), following: boundary(tail.first))
        }
        guard let old = readings(a, before), let new = readings(b, after),
              old.leftKind == new.leftKind, old.rightKind == new.rightKind,
              old.preceding == new.preceding || old.left.startIndex == a.startIndex || new.left.startIndex == b.startIndex,
              old.following == new.following || old.right.endIndex == a.endIndex || new.right.endIndex == b.endIndex,
              old.gap.utf8.elementsEqual(new.gap.utf8) else { return nil }
        func outside(_ i: Int, _ j: Int) -> Bool {
            i < old.start && j < new.start || i > old.last && j > new.last
        }
        func same(_ x: Substring, _ y: Substring) -> Bool {
            x.lazy.filter { !$0.isWhitespace }.elementsEqual(y.lazy.filter { !$0.isWhitespace })
        }
        let first = same(old.left, new.left), second = same(old.right, new.right)
        let movedValue = same(old.left, new.right) || same(old.right, new.left)
        // An unchanged reading can move across another one. Keep an inline
        // move together, but preserve tab-separated entries and repeated units.
        func sameLabel(_ r: Readings) -> Bool {
            same(r.left[..<r.leftNumber.range.lowerBound], r.right[..<r.rightNumber.range.lowerBound])
                && same(r.left[r.leftNumber.range.upperBound...], r.right[r.rightNumber.range.upperBound...])
        }
        if !first, !second, movedValue, !old.gap.contains(where: delimiter), !sameLabel(old) || !sameLabel(new) {
            moved.append((old.leftNumber.range, new.rightNumber.range))
        }
        let x = old.left.startIndex, y = new.left.startIndex, p = old.right.endIndex, q = new.right.endIndex
        var cuts: [Pair] = [(x..<x, y..<y)]
        // Preserve the anchors of each unchanged reading so internal spacing
        // is still a formatting decision, not a numeric change.
        func keep(_ l: ArraySlice<Token>, _ r: ArraySlice<Token>) -> Bool {
            guard l.count == r.count else { return false }
            for (i, j) in zip(l, r) {
                guard i.id == j.id else { return false }
                cuts.append((i.range, j.range))
            }
            return true
        }
        if first, !keep(before[old.start..<old.middle], after[new.start..<new.middle]) { return nil }
        cuts.append((old.gap.startIndex..<old.gap.endIndex, new.gap.startIndex..<new.gap.endIndex))
        if second, !keep(before[old.middle...old.last], after[new.middle...new.last]) { return nil }
        cuts.append((p..<p, q..<q))
        matches.removeAll { !outside($0.0, $0.1) }
        return cuts
    }

    /// A shared value can otherwise move between two complete
    /// readings, e.g. “10 °C/h, 12 °C/h” → “12 °F/min, 14 °F/min”.
    private static func alignedReadings(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token], _ matches: [(Int, Int)]
    ) throws -> Bool {
        // A second clock can reuse the first clock's AM/PM label.
        // Pair it by position only when it follows a time in both drafts.
        func suffix(_ text: Substring, _ tokens: [Token], _ i: Int) -> Bool {
            guard i > 0 else { return false }
            let label = text[tokens[i].range]
            guard label.utf8.count == 2, label.lowercased() == "am" || label.lowercased() == "pm" else { return false }
            let preceding = tokens[i - 1].range
            guard !text[preceding.upperBound..<tokens[i].range.lowerBound].contains(where: delimiter) else { return false }
            var clock = ReviewDetails.Clock(rest: text[preceding])
            return clock.time(short: true) && clock.rest.isEmpty
        }
        func currency(_ prefix: Substring) -> Bool {
            if prefix.utf8.count == 3 && ReviewDetails.currencyCodes.contains(String(prefix)) { return true }
            return prefix.unicodeScalars.first?.properties.generalCategory == .currencySymbol
        }
        guard matches.contains(where: { x, y in
            x != y && (number(a, before[x]) || suffix(a, before, x) && suffix(b, after, y))
        }) else { return false }
        var changed = 0
        for i in before.indices {
            if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
            if before[i].id == after[i].id { continue }
            let old = number(a, before[i])
            guard old == number(b, after[i]) else { return false }
            if old {
                if i > 0 {
                    let first = a[before[i - 1].range.upperBound..<before[i].range.lowerBound]
                    let second = b[after[i - 1].range.upperBound..<after[i].range.lowerBound]
                    // Each slot follows the same fixed label or column
                    // break. Equal word counts alone do not imply a table.
                    guard first.utf8.elementsEqual(second.utf8),
                          before[i - 1].id == after[i - 1].id || first.contains(where: delimiter)
                            || (currency(a[before[i - 1].range]) && currency(b[after[i - 1].range]))
                    else { return false }
                }
                changed += 1
            }
        }
        return changed > 1
    }

    /// In "10, 20, 30" → "20, 30, 40", following a shared value
    /// into the next slot can turn a replacement into a deletion and
    /// an insertion. Require identical intervening text, byte by byte.
    private static func fixedValues(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token]
    ) throws -> Bool {
        var x = a.startIndex, y = b.startIndex
        var hasValue = false
        func clockLabels(_ x: Substring, _ y: Substring) -> Bool {
            if (x == "AM" || x == "PM") && (y == "AM" || y == "PM") { return true }
            return (ReviewDetails.zoneName(x) != nil && ReviewDetails.zoneName(y, allowingCode: true) != nil)
                || (ReviewDetails.zoneName(y) != nil && ReviewDetails.zoneName(x, allowingCode: true) != nil)
        }
        var hasClockLabels = false
        // Only v-prefixed version tokens may contain the internal dot.
        func version(_ text: Substring, _ token: Token) -> Bool {
            let bytes = text.utf8[token.range]
            guard let v = bytes.first, v | 32 == 118, let digit = bytes.dropFirst().first else { return false }
            return (48...57).contains(digit) && bytes.contains(46)
        }
        for i in before.indices {
            if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
            let first = before[i], second = after[i]
            if first.id == second.id { continue }
            if (number(a, first) && number(b, second)) || (isLink(a, first) && isLink(b, second))
                || (version(a, first) && version(b, second)) {
                hasValue = true
            } else if before.count <= DraftReview.groupLimit && clockLabels(a[first.range], b[second.range]) {
                hasClockLabels = true
            } else if !ReviewDetails.isEnglishMonth(a[first.range]) || !ReviewDetails.isEnglishMonth(b[second.range]) {
                return false
            }
            guard a[x..<first.range.lowerBound].utf8.elementsEqual(b[y..<second.range.lowerBound].utf8)
            else { return false }
            x = first.range.upperBound
            y = second.range.upperBound
        }
        if hasClockLabels {
            // There must be two clock slots that stay in place. Do
            // not use an all-caps abbreviation alone to realign prose.
            var fixed = 0
            for i in before.indices where before[i].id == after[i].id && number(a, before[i]) {
                var clock = ReviewDetails.Clock(rest: a[before[i].range])
                if clock.time(short: true) && clock.rest.isEmpty { fixed += 1 }
            }
            guard fixed >= 2 else { return false }
            hasValue = true
        }
        return hasValue && a[x...].utf8.elementsEqual(b[y...].utf8)
    }

    /// Recognize X + separator + Y and Y + separator + X. Only cut
    /// at token boundaries. The fixed part can include a starting or
    /// ending time, row label or another unchanged field.
    private static func exchangedPair(
        _ a: Substring, _ b: Substring, _ left: ArraySlice<Token>, _ right: ArraySlice<Token>
    ) -> (gap: Pair, hasLabel: Bool)? {
        guard let x = left.first, let y = right.first, let last = left.last, let final = right.last,
              a.utf8[x.range.lowerBound..<last.range.upperBound].count
                == b.utf8[y.range.lowerBound..<final.range.upperBound].count,
              let i = left.lastIndex(where: { $0.id == y.id }),
              let j = right.lastIndex(where: { $0.id == x.id }) else { return nil }
        let m = right.endIndex - j, n = left.endIndex - i
        guard m + n <= left.count else { return nil }
        let p = left[left.startIndex + m - 1].range.upperBound
        let q = right[right.startIndex + n - 1].range.upperBound
        let old = p..<left[i].range.lowerBound, new = q..<right[j].range.lowerBound
        func separated(_ text: Substring) -> Bool {
            var space = false
            for c in text {
                if delimiter(c) || "，；|｜;".contains(c) || (space && c == "至") { return true }
                space = c.isWhitespace
            }
            return false
        }
        // A rotation of three values also looks like a swap of two
        // blocks. Never cut through a run of independent slots.
        let gap = a[old], first = a[x.range.lowerBound..<p], second = b[y.range.lowerBound..<q]
        guard separated(gap), !separated(first), !separated(second),
              gap.utf8.elementsEqual(b[new].utf8),
              first.utf8.elementsEqual(b[new.upperBound..<final.range.upperBound].utf8),
              second.utf8.elementsEqual(a[old.upperBound..<last.range.upperBound].utf8)
        else { return nil }
        let between = left[(left.startIndex + m)..<i]
        return ((old, new), between.contains { number(a, $0) })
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
        // An explicit switch state next to a numeric column is a
        // separate field. Continue treating “12<TAB>kg” as one value.
        func state(_ field: Substring) -> Bool {
            var cell = field
            while ReviewDetails.space(cell.first) { cell = cell.dropFirst() }
            while ReviewDetails.space(cell.last) { cell = ReviewDetails.withoutLast(cell) }
            guard cell.utf8.count <= 8 else { return false }
            switch cell.lowercased() {
            case "on", "off", "yes", "no", "true", "false", "enabled", "disabled", "开", "关", "開", "關", "是", "否":
                return true
            default: return false
            }
        }
        if first.contains(.number) && state(next) || second.contains(.number) && state(field) { return true }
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
