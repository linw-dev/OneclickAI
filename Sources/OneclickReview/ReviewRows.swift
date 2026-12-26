import Foundation

extension DraftReview {
    /// Two edit IDs that control the same task before and after a reordering.
    /// IDs belong to this review. An edit can cover just part of a task's text.
    public struct TaskMove: Equatable, Sendable {
        public enum Conflict: Equatable, Sendable {
            /// Neither position contains this task.
            case missing
            /// Both positions contain this task.
            case duplicate
        }

        /// Edit that controls the task at its original position.
        public let originalID: Int
        /// Edit that controls the task at its proposed position.
        public let proposedID: Int

        /// Check the same set used by preview(rejecting:). This never changes a choice.
        public func conflict(rejecting exclusions: Set<Int>) -> Conflict? {
            let keep = exclusions.contains(originalID)
            guard keep != exclusions.contains(proposedID) else { return nil }
            return keep ? .duplicate : .missing
        }
    }

    /// Exact plain-task permutations under unchanged increasing numbers or HH:mm labels.
    /// Computed on request in original edit order. Cache this array while toggling choices.
    /// At most groupLimit entries. A move needs a single edit on each affected row.
    /// Each edit appears at most once on each side. Repeated names, ambiguous layouts,
    /// grouped reviews, cancellation or drafts above 16 KiB or 512 lines can yield no moves.
    /// An empty result does not establish that every task is present.
    public var taskMoves: [TaskMove] {
        guard !grouped, edits.count > 1, !Task.isCancelled else { return [] }
        return (try? ReviewFields.taskMoves(edits)) ?? []
    }
}

extension ReviewFields {
    private typealias LabeledRow = (header: Range<String.Index>, body: Substring)

    // Keep the fast path out of numbered lists and schedules. The first
    // label can sit just before a common prefix cut.
    private static func labelStart(in text: Substring, before first: String.Index) -> String.Index? {
        let head = text.base[..<first].suffix(48)
        let line = head.lastIndex(where: \.isNewline).map { head.index(after: $0) } ?? text.base.startIndex
        guard line >= head.startIndex,
              text.base[line...].prefix(12).first(where: { $0 != " " && $0 != "\t" })?.isNumber == true
        else { return nil }
        return line
    }

    private static let scheduleLimit = 2_048

    private static func rowNumber(_ text: Substring) -> Substring? {
        let label = text.prefix(5).prefix(while: \.isNumber)
        guard (1...4).contains(label.count), label.endIndex < text.endIndex else { return nil }
        return label
    }

    private static func isListMark(_ text: Substring) -> Bool {
        guard let mark = text.first, ".)、．）".contains(mark) else { return false }
        if mark == "." { return text.dropFirst().first?.isWhitespace == true }
        if mark == "．" { return text.dropFirst().first?.isNumber != true }
        return true
    }

    // An initial digit alone could be a date, price or version. A fixed
    // row move needs a valid first header and at least a second header.
    // Stay conservative when a short lookahead cannot see the next line.
    static func mayHaveRows(_ text: Substring, from first: String.Index, to last: String.Index) -> Bool {
        guard let line = labelStart(in: text, before: first) else { return false }
        let rest = text.base[line...].drop { $0 == " " || $0 == "\t" }
        guard let label = rowNumber(rest) else { return false }
        if rest[label.endIndex] == ":" {
            guard text.base.utf8[line..<last].count <= scheduleLimit else { return false }
        } else if !isListMark(rest[label.endIndex...]) { return false }
        // Skip the ASCII part of a long first line. Leave Unicode line
        // breaks and their exact grapheme boundaries to the original reader.
        guard let possible = text.utf8[first..<last].firstIndex(where: { $0 >= 128 || (10...13).contains($0) })
        else { return false }
        guard let start = String.Index(possible, within: text.base) else { return true }
        let sample = text[start..<last].prefix(96)
        guard let stop = sample.firstIndex(where: \.isNewline) else { return sample.endIndex < last }
        let next = sample[sample.index(after: stop)...].drop { $0 == " " || $0 == "\t" }
        return next.first?.isNumber ?? true
    }

    /// Read one run of increasing item numbers or fixed-width clock times.
    /// Each header includes the preceding line break, indentation and spacing.
    private static func labeledRows(
        _ text: Substring, from first: String.Index, to end: String.Index
    ) throws -> (rows: [LabeledRow], timed: Bool)? {
        guard var line = labelStart(in: text, before: first) else { return nil }
        let stop = text[end...].firstIndex(where: \.isNewline) ?? text.endIndex
        var result = [LabeledRow]()
        var start = text.startIndex
        var previousNumber: Int?
        var previousTime: Substring?
        while line < stop {
            if result.count.isMultiple(of: 256) { try Task.checkCancellation() }
            let rest = text.base[line..<stop].drop { $0 == " " || $0 == "\t" }
            guard let label = rowNumber(rest) else { return nil }
            let mark = rest[label.endIndex], tail: Substring
            if mark == ":" {
                // A short schedule must have all its task text inside the
                // comparison window. A clipped fragment can match by accident.
                let stamp = rest.prefix(5)
                var clock = ReviewDetails.Clock(rest: stamp)
                guard previousNumber == nil, stamp.utf8.count == 5, clock.time(short: false), clock.rest.isEmpty,
                      text.base.utf8[line..<stop].count <= scheduleLimit else { return nil }
                if let previousTime, !previousTime.utf8.lexicographicallyPrecedes(stamp.utf8) { return nil }
                previousTime = stamp
                tail = rest[stamp.endIndex...]
                guard tail.first == " " || tail.first == "\t" else { return nil }
            } else {
                guard previousTime == nil, isListMark(rest[label.endIndex...]) else { return nil }
                var n = 0
                for c in label {
                    guard let digit = c.wholeNumberValue, digit < 10 else { return nil }
                    n = 10 * n + digit
                }
                if let previousNumber, previousNumber >= n { return nil }
                previousNumber = n
                tail = rest[label.endIndex...].dropFirst()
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

    // Inspect complete rows, including unchanged ones. Matching just the edited
    // words could mistake "Call Alex / Meet Lee" for a swap of entire tasks.
    fileprivate static func taskMoves(_ edits: [DraftReview.Edit]) throws -> [DraftReview.TaskMove] {
        guard let first = edits.first else { return [] }
        let a = first.original.base, b = first.proposed.base
        let limit = 512
        guard max(a.utf8.count, b.utf8.count) <= 16_384,
              edits.allSatisfy({ !$0.original.contains(where: \.isNewline) && !$0.proposed.contains(where: \.isNewline) })
        else { return [] }
        let old = a.split(maxSplits: limit, omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let new = b.split(maxSplits: limit, omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard old.count == new.count, old.count <= limit else { return [] }

        // A single decision must control the entire difference on each moved row.
        let owner = Dictionary(edits.map { ($0.line - 1, $0.id) }, uniquingKeysWith: { _, _ in -1 })
        func possible(_ line: Substring) -> Bool {
            let rest = line.drop { $0 == " " || $0 == "\t" }
            guard let label = rowNumber(rest) else { return false }
            return rest[label.endIndex] == ":" || isListMark(rest[label.endIndex...])
        }
        func inspect(_ rows: Range<Int>) throws -> [DraftReview.TaskMove] {
            let start = rows.lowerBound, last = rows.upperBound - 1
            let x = a[old[start].startIndex..<old[last].endIndex]
            let y = b[new[start].startIndex..<new[last].endIndex]
            guard let (before, timed) = try labeledRows(x, from: x.startIndex, to: x.endIndex),
                  let (after, alsoTimed) = try labeledRows(y, from: y.startIndex, to: y.endIndex),
                  timed == alsoTimed, before.count == rows.count, after.count == rows.count,
                  plainTaskRotation(before, after) else { return [] }
            var destinations = [Substring: Int]()
            for i in before.indices {
                guard a[before[i].header].utf8.elementsEqual(b[after[i].header].utf8),
                      destinations.updateValue(i, forKey: after[i].body) == nil else { return [] }
            }
            var moves = [DraftReview.TaskMove]()
            for i in before.indices {
                guard let j = destinations[before[i].body] else { return [] }
                if i == j {
                    guard owner[start + i] == nil else { return [] }
                    continue
                }
                guard let source = owner[start + i], let dest = owner[start + j], source >= 0, dest >= 0,
                      edits[source].original.startIndex >= before[i].body.startIndex,
                      edits[source].original.endIndex <= before[i].body.endIndex,
                      edits[dest].proposed.startIndex >= after[j].body.startIndex,
                      edits[dest].proposed.endIndex <= after[j].body.endIndex else { return [] }
                moves.append(.init(originalID: source, proposedID: dest))
            }
            return moves
        }
        var result = [DraftReview.TaskMove]()
        var start = 0
        for i in 0...old.count {
            if i.isMultiple(of: 64) { try Task.checkCancellation() }
            if i < old.count, possible(old[i]) || possible(new[i]) { continue }
            if i - start > 1 { result += try inspect(start..<i) }
            start = i + 1
        }
        try Task.checkCancellation()
        return result
    }

    /// Keep identical labels in place while the tasks move. For ordinary
    /// lists, group a move if a mixed decision could split a flagged value.
    static func fixedRows(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        first: Int, shared: Int
    ) throws -> [Pair]? {
        guard let (old, timed) = try labeledRows(a, from: before[first].range.lowerBound,
                                                 to: before[before.count - shared - 1].range.upperBound),
              let (new, alsoTimed) = try labeledRows(b, from: after[first].range.lowerBound,
                                                     to: after[after.count - shared - 1].range.upperBound),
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
