import Foundation

extension ReviewFields {
    private typealias LabeledRow = (header: Range<String.Index>, body: Substring)

    /// Read one run of increasing item numbers or fixed-width clock times.
    /// Each header includes the preceding line break, indentation and spacing.
    private static func labeledRows(
        _ text: Substring, _ tokens: [Token], first: Int, shared: Int
    ) throws -> (rows: [LabeledRow], timed: Bool)? {
        // A trimmed common prefix can end just after the first "1.".
        let head = text.base[..<tokens[first].range.lowerBound].suffix(48)
        var line = head.lastIndex(where: \.isNewline).map { head.index(after: $0) } ?? text.base.startIndex
        guard line >= head.startIndex,
              text.base[line...].prefix(12).first(where: { $0 != " " && $0 != "\t" })?.isNumber == true
        else { return nil }
        let end = tokens[tokens.count - shared - 1].range.upperBound
        let stop = text[end...].firstIndex(where: \.isNewline) ?? text.endIndex
        var result = [LabeledRow]()
        var start = text.startIndex
        var previousNumber: Int?
        var previousTime: Substring?
        while line < stop {
            if result.count.isMultiple(of: 256) { try Task.checkCancellation() }
            let rest = text.base[line..<stop].drop { $0 == " " || $0 == "\t" }
            let label = rest.prefix(5).prefix(while: \.isNumber)
            guard (1...4).contains(label.count), label.endIndex < rest.endIndex else { return nil }
            let mark = rest[label.endIndex], tail: Substring
            if mark == ":" {
                // A short schedule must have all its task text inside the
                // comparison window. A clipped fragment can match by accident.
                let stamp = rest.prefix(5)
                var clock = ReviewDetails.Clock(rest: stamp)
                guard previousNumber == nil, stamp.utf8.count == 5, clock.time(short: false), clock.rest.isEmpty,
                      text.base.utf8[line..<stop].count <= 2_048 else { return nil }
                if let previousTime, !previousTime.utf8.lexicographicallyPrecedes(stamp.utf8) { return nil }
                previousTime = stamp
                tail = rest[stamp.endIndex...]
                guard tail.first == " " || tail.first == "\t" else { return nil }
            } else {
                guard previousTime == nil, ".)、．）".contains(mark) else { return nil }
                var n = 0
                for c in label {
                    guard let digit = c.wholeNumberValue, digit < 10 else { return nil }
                    n = 10 * n + digit
                }
                if let previousNumber, previousNumber >= n { return nil }
                previousNumber = n
                tail = rest[label.endIndex...].dropFirst()
                if mark == "." && tail.first?.isWhitespace != true { return nil }
                if mark == "．" && tail.first?.isNumber == true { return nil }
            }
            let body = tail.drop { $0 == " " || $0 == "\t" }.prefix { !$0.isNewline }
            guard !body.isEmpty, body.endIndex > start else { return nil }
            if previousTime != nil {
                guard body.startIndex >= text.startIndex,
                      body.endIndex == text.base.endIndex || text.base[body.endIndex].isNewline else { return nil }
            }
            result.append((start..<max(start, body.startIndex), body))
            start = body.endIndex
            if start == stop { break }
            line = text.index(after: start)
        }
        guard result.count > 1 else { return nil }
        return (rows: result, timed: previousTime != nil)
    }

    // Only distinct tasks that match byte for byte may change time slots.
    // A leading time zone or day period might belong to the clock itself.
    private static func plainTaskRotation(_ old: [LabeledRow], _ new: [LabeledRow]) -> Bool {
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
            guard plain(row.body), tasks.insert(Array(row.body.utf8)).inserted else { return false }
        }
        for row in new {
            guard tasks.remove(Array(row.body.utf8)) != nil else { return false }
        }
        return tasks.isEmpty
    }

    /// Keep identical labels in place while the tasks move. For ordinary
    /// lists, group a move if a mixed decision could split a flagged value.
    static func fixedRows(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        first: Int, shared: Int
    ) throws -> [Pair]? {
        guard let (old, timed) = try labeledRows(a, before, first: first, shared: shared),
              let (new, alsoTimed) = try labeledRows(b, after, first: first, shared: shared),
              timed == alsoTimed, let x = old.last, let y = new.last else { return nil }
        let tail = (x.body.endIndex..<a.endIndex, y.body.endIndex..<b.endIndex)
        guard a[tail.0].utf8.elementsEqual(b[tail.1].utf8) else { return nil }
        let common = min(old.count, new.count)
        guard (0..<common).allSatisfy({ a[old[$0].header].utf8.elementsEqual(b[new[$0].header].utf8) })
        else { return nil }
        func changed(_ i: Int) -> Bool { i >= common || !old[i].body.utf8.elementsEqual(new[i].body.utf8) }
        if timed {
            guard old.count == new.count, old.indices.lazy.filter(changed).prefix(3).count == 3,
                  plainTaskRotation(old, new) else { return nil }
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
}
