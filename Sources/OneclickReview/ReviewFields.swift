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
        coarse: Bool, matches: inout [(Int, Int)], moved: inout [Pair]
    ) throws -> [Pair] {
        let limit = min(before.count, after.count)
        if !coarse, limit > 1, max(before.count, after.count) <= DraftReview.groupLimit * 2,
           let gaps = sizeBoundaries(a, b, before, after, matches: &matches) {
            return gaps
        }
        if !coarse, limit > 1,
           let first = (0..<limit).first(where: { before[$0].id != after[$0].id }) {
            var shared = 0
            while shared + first + 1 < limit &&
                    before[before.count - shared - 1].id == after[after.count - shared - 1].id {
                shared += 1
            }
            if limit >= 4, let rows = try numberedRows(a, b, before, after, first: first, shared: shared) {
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
                matches.removeAll { left.indices.contains($0.0) }
                return [exchange.gap]
            }
        }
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
            var gaps = [Range<String.Index>]()
            for i in span {
                if i.isMultiple(of: 1_024) { try Task.checkCancellation() }
                let end = i + 1 < words.count ? words[i + 1].range.lowerBound : text.endIndex
                let gap = words[i].range.upperBound..<end
                if text[gap].contains(where: \.isNewline) { gaps.append(gap) }
            }
            return gaps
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
            guard passage.count <= 256, passage.contains(where: { $0 == 58 || $0 == 36 || $0 == 45 || $0 >= 128 })
            else { return nil }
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

    /// Keep unchanged list markers in place when a task moves, including
    /// rotations and task names containing their own punctuation.
    private static func numberedRows(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        first: Int, shared: Int
    ) throws -> [Pair]? {
        typealias Item = (header: Range<String.Index>, body: Substring)
        func items(_ text: Substring, _ tokens: [Token]) throws -> ([Item], Bool)? {
            // A trimmed common prefix can end just after the first "1.".
            let head = text.base[..<tokens[first].range.lowerBound].suffix(48)
            var line = head.lastIndex(where: \.isNewline).map { head.index(after: $0) } ?? text.base.startIndex
            guard line >= head.startIndex,
                  text.base[line...].prefix(12).first(where: { $0 != " " && $0 != "\t" })?.isNumber == true
            else { return nil }
            let end = tokens[tokens.count - shared - 1].range.upperBound
            let stop = text[end...].firstIndex(where: \.isNewline) ?? text.endIndex
            var result = [Item]()
            var start = text.startIndex, previous: Int?
            var lastClock: Substring?
            while line < stop {
                if result.count.isMultiple(of: 256) { try Task.checkCancellation() }
                let rest = text.base[line..<stop].drop { $0 == " " || $0 == "\t" }
                let label = rest.prefix(5).prefix(while: \.isNumber)
                guard (1...4).contains(label.count), label.endIndex < rest.endIndex else { return nil }
                let mark = rest[label.endIndex], tail: Substring
                if mark == ":" {
                    let stamp = rest.prefix(5)
                    var clock = ReviewDetails.Clock(rest: stamp)
                    guard previous == nil, stamp.utf8.count == 5, clock.time(short: false), clock.rest.isEmpty,
                          text.base.utf8[line..<stop].count <= 2_048 else { return nil }
                    if let lastClock, !lastClock.utf8.lexicographicallyPrecedes(stamp.utf8) { return nil }
                    lastClock = stamp
                    tail = rest[stamp.endIndex...]
                    guard tail.first == " " || tail.first == "\t" else { return nil }
                } else {
                    guard lastClock == nil, ".)、．）".contains(mark) else { return nil }
                    var n = 0
                    for c in label {
                        guard let digit = c.wholeNumberValue, digit < 10 else { return nil }
                        n = 10 * n + digit
                    }
                    if let previous, previous >= n { return nil }
                    previous = n
                    tail = rest[label.endIndex...].dropFirst()
                    if mark == "." && tail.first?.isWhitespace != true { return nil }
                    if mark == "．" && tail.first?.isNumber == true { return nil }
                }
                let body = tail.drop { $0 == " " || $0 == "\t" }.prefix { !$0.isNewline }
                guard !body.isEmpty, body.endIndex > start else { return nil }
                if lastClock != nil {
                    guard body.startIndex >= text.startIndex,
                          body.endIndex == text.base.endIndex || text.base[body.endIndex].isNewline else { return nil }
                }
                result.append((start..<max(start, body.startIndex), body))
                start = body.endIndex
                if start == stop { break }
                line = text.index(after: start)
            }
            return result.count > 1 ? (result, lastClock != nil) : nil
        }
        guard let (old, timed) = try items(a, before), let (new, alsoTimed) = try items(b, after), timed == alsoTimed,
              let x = old.last, let y = new.last else { return nil }
        let tail = (x.body.endIndex..<a.endIndex, y.body.endIndex..<b.endIndex)
        guard a[tail.0].utf8.elementsEqual(b[tail.1].utf8) else { return nil }
        let common = min(old.count, new.count)
        guard (0..<common).allSatisfy({ a[old[$0].header].utf8.elementsEqual(b[new[$0].header].utf8) })
        else { return nil }
        func changed(_ i: Int) -> Bool { i >= common || !old[i].body.utf8.elementsEqual(new[i].body.utf8) }
        // A three-way rotation can align the tasks instead of their fixed
        // times. Reserve these labels only for a permutation of plain tasks.
        if timed {
            guard old.count == new.count, old.indices.lazy.filter(changed).prefix(3).count == 3 else { return nil }
            func plain(_ task: Substring) -> Bool {
                let head = task.prefix(4).lowercased()
                let word = head.prefix(while: ReviewDetails.isWord)
                return task.first?.isLetter == true && task.last?.isWhitespace != true && !task.contains("\t")
                    && !head.hasPrefix("a.m") && !head.hasPrefix("p.m")
                    && !["am", "pm", "gmt", "utc"].contains(word)
                    && ReviewDetails.zoneName(task, allowingCode: true) == nil
                    && !ReviewDetails.isChinesePeriod(task.prefix(2)) && ReviewDetails.inChange(task).isEmpty
            }
            var tasks = Set<[UInt8]>()
            for row in old {
                guard plain(row.body), tasks.insert(Array(row.body.utf8)).inserted else { return nil }
            }
            for row in new {
                guard tasks.remove(Array(row.body.utf8)) != nil else { return nil }
            }
            var cuts = old.indices.map { (old[$0].header, new[$0].header) }
            if !tail.0.isEmpty { cuts.append(tail) }
            return cuts
        }
        // Group only if the same task would move across marked and
        // unmarked decisions. An unrelated price change stays independent.
        func marked(_ i: Int) -> Bool {
            i < common && (!ReviewDetails.inChange(old[i].body).isEmpty || !ReviewDetails.inChange(new[i].body).isEmpty)
        }
        typealias Source = (first: Int, last: Int, marked: Bool?)
        var sources = [[UInt8]: Source]()
        for i in old.indices where changed(i) {
            let key = Array(old[i].body.utf8)
            let flag = marked(i)
            if let prior = sources[key] {
                // Repeated task names may occur in both kinds of row.
                sources[key] = (prior.first, i, prior.marked == flag ? flag : nil)
            } else {
                sources[key] = (i, i, flag)
            }
        }
        var group = old.count != new.count
        var lower = common, upper = -1
        for i in new.indices where changed(i) {
            guard let prior = sources[Array(new[i].body.utf8)] else { continue }
            lower = min(lower, prior.first, i)
            upper = max(upper, prior.last, i)
            if prior.marked != marked(i) { group = true }
        }
        guard upper >= 0 else { return nil }
        // Keep the usual fine-grained alignment when every row
        // still starts at the same token index.
        if !group && before.count == after.count {
            var row = 1
            for i in before.indices where before[i].range.lowerBound == old[row].body.startIndex {
                if after[i].range.lowerBound != new[row].body.startIndex { break }
                row += 1
                if row == old.count { return nil }
            }
        }
        var cuts: [Pair]
        if old.count != new.count {
            guard let i = (0..<common).first(where: changed) else { return nil }
            let left = a.startIndex..<old[i].header.upperBound, right = b.startIndex..<new[i].header.upperBound
            guard a[left].utf8.elementsEqual(b[right].utf8) else { return nil }
            cuts = [(left, right)]
        } else {
            // Rows outside the moved block can still be decided separately.
            cuts = old.indices.compactMap { i in
                group && lower < i && i <= upper ? nil : (old[i].header, new[i].header)
            }
        }
        if !tail.0.isEmpty { cuts.append(tail) }
        return cuts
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
