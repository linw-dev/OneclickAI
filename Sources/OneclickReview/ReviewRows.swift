#if canImport(WASILibc)
import WASILibc
#elseif canImport(Glibc)
import Glibc
#else
import Foundation
#endif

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

    /// Exact task permutations under unchanged increasing numbers or HH:mm labels.
    /// A numbered task can mark every edit in its own cycle for review.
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
    private static let taskByteLimit = 16_384
    private static let taskLineLimit = 512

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

    // Only admit a single decimal identifier in a simple name. Keep
    // prices, measurements and time expressions on the normal field path.
    private static func numberedTask(_ title: Substring) -> Bool {
        let terminal = title.last.map { ".!?。！？".contains($0) } == true
        let name = terminal ? ReviewDetails.withoutLast(title) : title
        func digit(_ c: Character) -> Bool { c.unicodeScalars.first.map(ReviewDetails.isDigit) == true }
        guard let i = name.firstIndex(where: digit),
              name.allSatisfy({ $0.isLetter || digit($0) || " -_#".contains($0) }) else { return false }
        let prefix = name[..<i].split(separator: " ").last ?? ""
        let rest = name[i...].drop(while: digit)
        let suffix = rest.split(separator: " ").first ?? ""
        if let first = suffix.first, "点點时時年月日元圆圓円".contains(first) { return false }
        return !rest.contains(where: digit) && !ReviewDetails.isCurrencyUnit(prefix)
            && !ReviewDetails.endsInCurrency(prefix) && !ReviewDetails.isReadingUnit(suffix)
            && !ReviewDetails.isCurrencyUnit(suffix.prefix(2)) && !ReviewDetails.currencyName(suffix.prefix(3))
            && !ReviewDetails.isEnglishMonth(prefix) && !ReviewDetails.isEnglishMonth(suffix)
            && !["am", "pm"].contains(suffix.lowercased())
    }

    // Only distinct names that match byte for byte may change slots.
    // A leading time zone or day period might belong to the clock itself.
    private static func taskRotation(
        _ old: [LabeledRow], _ new: [LabeledRow], allowingNumbers: Bool = false
    ) -> (destinations: [Int], numbered: Set<Int>)? {
        var positions = [[UInt8]: Int]()
        for i in new.indices {
            guard positions.updateValue(i, forKey: Array(new[i].body.utf8)) == nil else { return nil }
        }
        var destinations = [Int](), seeds = [Int]()
        for i in old.indices {
            let task = old[i].body
            let head = task.prefix(4).lowercased()
            let word = head.prefix(while: ReviewDetails.isWord)
            guard let j = positions.removeValue(forKey: Array(task.utf8)),
                  task.first?.isLetter == true, task.last?.isWhitespace != true, !task.contains("\t"),
                  !head.hasPrefix("a.m"), !head.hasPrefix("p.m"),
                  !["am", "pm", "gmt", "utc"].contains(word),
                  !ReviewDetails.isChinesePeriod(task.prefix(2)) else { return nil }
            let cues = ReviewDetails.inChange(task)
            if !cues.isEmpty {
                guard allowingNumbers, cues == .number, numberedTask(task) else { return nil }
                seeds.append(i)
            }
            guard ReviewDetails.zoneName(task, allowingCode: true) == nil ||
                    (cues == .number && ReviewDetails.orderCode(task, addingSuffix: false)?.startIndex == task.startIndex)
            else { return nil }
            destinations.append(j)
        }
        guard positions.isEmpty else { return nil }

        // Keeping just part of a cycle drops and duplicates tasks.
        // Follow the permutation once per affected slot. An interleaved
        // cycle of plain tasks can still take the proposed order.
        var numbered = Set<Int>()
        for var i in seeds where destinations[i] != i {
            while numbered.insert(i).inserted { i = destinations[i] }
        }
        // A fixed numbered row alone is no evidence of a numbered move.
        guard seeds.isEmpty || !numbered.isEmpty else { return nil }
        return (destinations, numbered)
    }

    // A run needs two labels. The common prefix can hide one of them.
    // Check only the marks after possible digits
    // before splitting ordinary prose into lines. Every non-ASCII digit ends
    // in a continuation byte, so leave its interpretation to rowNumber.
    private static func mayHaveTaskLabels<S: StringProtocol>(_ text: S, clipped: Bool = false) -> Bool {
        text.utf8.withContiguousStorageIfAvailable { bytes in
            var seen = clipped
            for i in bytes.indices.dropFirst() {
                switch bytes[i] {
                case 41, 46, 58: break // ) . :
                case 0xe3: // 、
                    guard i + 2 < bytes.count, bytes[i + 1] == 0x80, bytes[i + 2] == 0x81 else { continue }
                case 0xef: // ） ．
                    guard i + 2 < bytes.count, bytes[i + 1] == 0xbc,
                          bytes[i + 2] == 0x89 || bytes[i + 2] == 0x8e else { continue }
                default: continue
                }
                let prior = bytes[i - 1]
                guard (48...57).contains(prior) || prior >= 128 else { continue }
                if seen { return true }
                seen = true
            }
            return false
        } ?? true
    }

    private struct TaskRun {
        let start: Int
        let old: [LabeledRow]
        let new: [LabeledRow]
        let destinations: [Int]
        let numbered: Set<Int>

        func details(_ row: Int) -> ReviewDetails { numbered.contains(row) ? .number : [] }

        func choices() -> [DraftReview.Change] {
            var changes = [DraftReview.Change]()
            for i in old.indices where destinations[i] != i {
                var u = old[i].body, v = new[i].body
                // Preserve whole names in lists with numbered moves. For
                // plain tasks a shared ideograph can stand on its own.
                if numbered.isEmpty {
                    while let first = u.first, !ReviewDetails.isWord(first),
                          let other = v.first, first.utf8.elementsEqual(other.utf8) {
                        u.removeFirst()
                        v.removeFirst()
                    }
                    while let last = u.last, !ReviewDetails.isWord(last),
                          let other = v.last, last.utf8.elementsEqual(other.utf8) {
                        u.removeLast()
                        v.removeLast()
                    }
                }
                changes.append((u.startIndex..<u.endIndex, v.startIndex..<v.endIndex, details(i)))
            }
            return changes
        }
    }

    // The UTF-8 view is well formed. These scalars are always grapheme
    // boundaries except for CRLF, which must be consumed together.
    private static func taskLines<S: StringProtocol>(
        _ text: S, limit: Int
    ) -> [Substring] where S.SubSequence == Substring {
        text.utf8.withContiguousStorageIfAvailable { bytes in
            var rows = [Substring]()
            var start = text.startIndex, i = 0
            while i < bytes.count, rows.count < limit {
                let width = ReviewRegion.breakWidth(bytes, at: i)
                guard width > 0 else { i += 1; continue }
                let end = text.utf8.index(text.startIndex, offsetBy: i)
                rows.append(text[start..<end])
                start = text.utf8.index(end, offsetBy: width)
                i += width
            }
            rows.append(text[start...])
            return rows
        } ?? text.split(maxSplits: limit, omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    }

    static func containsTaskRun(_ a: Substring, _ b: Substring) throws -> Bool {
        guard max(a.utf8.count, b.utf8.count) <= scheduleLimit,
              max(a.base.utf8.count, b.base.utf8.count) <= taskByteLimit,
              mayHaveTaskLabels(a, clipped: true) else { return false }
        return try !taskRuns(a.base, b.base, window: (a, b)).isEmpty
    }

    // Verify whole runs, including unchanged rows. A task with two possible
    // destinations, or a number that changed along with a task, is ambiguous.
    private static func taskRuns(
        _ a: String, _ b: String, window: (Substring, Substring)? = nil
    ) throws -> [TaskRun] {
        guard window != nil || mayHaveTaskLabels(a) else { return [] }
        let old = taskLines(a, limit: taskLineLimit), new = taskLines(b, limit: taskLineLimit)
        guard old.count == new.count, old.count <= taskLineLimit else { return [] }
        func possible(_ line: Substring) -> Bool {
            let rest = line.drop { $0 == " " || $0 == "\t" }
            guard let label = rowNumber(rest) else { return false }
            if rest[label.endIndex] != ":" { return isListMark(rest[label.endIndex...]) }
            // An isolated HH:mm value with no separator or task can be a
            // separate field just above a numbered list or schedule.
            guard rest.utf8.count == 5 else { return true }
            var clock = ReviewDetails.Clock(rest: rest)
            return !(clock.time(short: false) && clock.rest.isEmpty)
        }
        func hasClock(_ row: Substring) -> Bool {
            (row.contains("点") || row.contains("點")) &&
                row.indices.contains { ReviewDetails.isChinesePeriod(row[$0...].prefix(2)) }
        }
        var runs = [TaskRun]()
        var start = 0
        for i in 0...old.count {
            if i.isMultiple(of: 64) { try Task.checkCancellation() }
            if i < old.count, possible(old[i]) || possible(new[i]) { continue }
            defer { start = i + 1 }
            guard i - start >= 2 else { continue }
            let x = a[old[start].startIndex..<old[i - 1].endIndex]
            let y = b[new[start].startIndex..<new[i - 1].endIndex]
            if let (left, right) = window {
                // The original comparison and the entire run must still fit
                // in one short window, including any clipped task text.
                func fits(_ run: Substring, _ part: Substring, from first: String.Index?) -> Bool {
                    let lo = min(first ?? run.startIndex, part.startIndex), hi = max(run.endIndex, part.endIndex)
                    return run.startIndex < part.endIndex && part.startIndex < run.endIndex &&
                        run.base.utf8[lo..<hi].count <= scheduleLimit
                }
                guard fits(x, left, from: runs.first?.old[0].header.lowerBound),
                      fits(y, right, from: runs.first?.new[0].header.lowerBound) else { continue }
            }
            guard x.utf8.count == y.utf8.count, !x.utf8.elementsEqual(y.utf8),
                  let (before, timed) = try labeledRows(x, from: x.startIndex, to: x.endIndex),
                  let (after, alsoTimed) = try labeledRows(y, from: y.startIndex, to: y.endIndex),
                  timed == alsoTimed, before.count == i - start, after.count == before.count,
                  before.indices.allSatisfy({ a[before[$0].header].utf8.elementsEqual(b[after[$0].header].utf8) }),
                  let rotation = taskRotation(before, after, allowingNumbers: true),
                  Set(before.map(\.body)).count == before.count else { continue }
            if window == nil, before.contains(where: { hasClock($0.body) }) { continue }
            runs.append(TaskRun(start: start, old: before, new: after,
                                destinations: rotation.destinations, numbered: rotation.numbered))
        }
        if window != nil, !runs.isEmpty {
            // A clipped title can hide part of a price, link or written time.
            // Keep existing choices for plain lists if another line
            // carries a cue. For numbered cycles the original task, its
            // destination and the cue are all known from complete rows.
            func plain(_ row: Substring) -> Bool {
                row.utf8.count <= scheduleLimit && ReviewDetails.inChange(row).isEmpty && !hasClock(row)
            }
            guard !runs.contains(where: { $0.old.contains(where: { hasClock($0.body) }) }) else { return [] }
            let covered = Set(runs.flatMap { $0.start..<($0.start + $0.old.count) })
            for i in old.indices where !covered.contains(i) {
                var x = old[i], y = new[i]
                // Compare complete rows, including unchanged long edges.
                let same = x.withUTF8 { p in y.withUTF8 { q in
                    guard let l = p.baseAddress, let r = q.baseAddress else { return p.isEmpty && q.isEmpty }
                    return p.count == q.count && memcmp(l, r, p.count) == 0
                } }
                if same { continue }
                guard plain(old[i]), plain(new[i]) else {
                    return runs.filter { !$0.numbered.isEmpty }
                }
            }
        }
        return runs
    }

    // The original task at the last changed slot must end an earlier
    // proposed row. Read both bodies on the full strings in case a
    // shared prefix or suffix was skipped. Only whole runs prove moves.
    private static func mayReorder(_ a: Substring, _ b: Substring) -> Bool {
        let old = taskLines(a, limit: taskLineLimit), new = taskLines(b, limit: taskLineLimit)
        guard old.count == new.count, old.count <= taskLineLimit else { return false }
        var scanned = 0
        for i in old.indices.dropFirst() where !old[i].utf8.elementsEqual(new[i].utf8) {
            let line = old[i], rest = line.drop { $0 == " " || $0 == "\t" }
            guard let label = rowNumber(rest) else { continue }
            let end = a.base[line.endIndex...].firstIndex(where: \.isNewline) ?? a.base.endIndex
            guard a.base.utf8[line.startIndex..<end].count <= scheduleLimit else { continue }
            let tail = a.base[label.endIndex..<end]
            let task = tail.dropFirst(tail.first == ":" ? 3 : 1).drop { $0 == " " || $0 == "\t" }
            guard !task.isEmpty else { continue }
            // Bound repeated searches. The fallback still checks all rows.
            scanned += b.utf8[..<new[i].startIndex].count
            if scanned > scheduleLimit { return true }
            if new[..<i].contains(where: {
                b.base.utf8[..<$0.endIndex].suffix(task.utf8.count).elementsEqual(task.utf8)
            }), ReviewDetails.inChange(task).isEmpty || numberedTask(task) { return true }
        }
        return false
    }

    // A longer title can shift every token index without splitting a
    // task. Skip the full scan only when the current anchors leave one
    // plain phrase per changed row and all outer whitespace is intact.
    private static func independentRows(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        _ matches: [(Int, Int)], _ cuts: [Pair]
    ) -> Bool {
        func phrase(_ gap: Substring) -> Substring? {
            guard let first = gap.firstIndex(where: { !$0.isWhitespace }),
                  let last = gap.lastIndex(where: { !$0.isWhitespace }),
                  gap[first...last].allSatisfy({ $0.isLetter || $0 == " " }) else { return nil }
            return gap[first...last]
        }
        var anchors = cuts + matches.map { (before[$0.0].range, after[$0.1].range) }
        anchors.sort { $0.0.lowerBound < $1.0.lowerBound }
        anchors.append((a.endIndex..<a.endIndex, b.endIndex..<b.endIndex))
        var x = a.startIndex, y = b.startIndex, prior: String.Index?
        for (u, v) in anchors {
            guard x <= u.lowerBound, y <= v.lowerBound else { return false }
            let old = a[x..<u.lowerBound], new = b[y..<v.lowerBound]
            defer { x = u.upperBound; y = v.upperBound }
            if old.utf8.elementsEqual(new.utf8) { continue }
            guard let p = phrase(old), let q = phrase(new),
                  old[..<p.startIndex].utf8.elementsEqual(new[..<q.startIndex].utf8),
                  old[p.endIndex...].utf8.elementsEqual(new[q.endIndex...].utf8) else { return false }
            if let prior, !a[prior..<p.startIndex].contains(where: \.isNewline) { return false }
            prior = p.endIndex
        }
        return prior != nil
    }

    // A changed title or footer can make token matches jump across a row
    // number or time. Preserve every existing cut outside each permutation,
    // replacing only the alignment of the list and matches across its edges.
    static func taskAnchors(
        _ a: Substring, _ b: Substring, _ before: [Token], _ after: [Token],
        matches: inout [(Int, Int)], cuts: inout [Pair], moved: inout [Pair]
    ) throws {
        guard max(a.utf8.count, b.utf8.count) <= scheduleLimit,
              max(a.base.utf8.count, b.base.utf8.count) <= taskByteLimit,
              // All supported breaks start with LF...CR, C2 or E2.
              a.utf8.contains(where: { (10...13).contains($0) || $0 == 0xc2 || $0 == 0xe2 }) else { return }
        let clipped = a.startIndex != a.base.startIndex || a.endIndex != a.base.endIndex
            || b.startIndex != b.base.startIndex || b.endIndex != b.base.endIndex
        if clipped {
            guard mayHaveTaskLabels(a, clipped: true), mayReorder(a, b) else { return }
            if moved.isEmpty, independentRows(a, b, before, after, matches, cuts) { return }
        }
        for run in try taskRuns(a.base, b.base, window: clipped ? (a, b) : nil) {
            var x = run.old[0].header.lowerBound, y = run.new[0].header.lowerBound
            // A standalone time above the schedule can equal its first
            // label. Keep the preceding break with the label as well.
            if x > a.startIndex, y > b.startIndex {
                let i = a.index(before: x), j = b.index(before: y)
                if a[i].utf8.elementsEqual(b[j].utf8) { x = i; y = j }
            }
            guard var p = run.old.last?.body.endIndex, var q = run.new.last?.body.endIndex else { continue }
            var headers = zip(run.old, run.new).map { ($0.header, $1.header) }
            headers[0] = (x..<headers[0].0.upperBound, y..<headers[0].1.upperBound)
            if clipped {
                headers = headers.map { u, v in
                    (u.clamped(to: a.startIndex..<a.endIndex), v.clamped(to: b.startIndex..<b.endIndex))
                }
                guard headers.allSatisfy({ a[$0.0].utf8.elementsEqual(b[$0.1].utf8) }) else { continue }
                (x, y) = (headers[0].0.lowerBound, headers[0].1.lowerBound)
                (p, q) = (min(p, a.endIndex), min(q, b.endIndex))
            }
            func intersects(_ u: Range<String.Index>, _ v: Range<String.Index>) -> Bool {
                !(u.upperBound <= x && v.upperBound <= y || u.lowerBound >= p && v.lowerBound >= q)
            }
            // A word crossing a fixed time is part of this rotation. Keep
            // unrelated compound fields atomic outside the run.
            guard moved.allSatisfy({ u, v in
                !intersects(u, v) || u.lowerBound >= x && u.upperBound <= p && v.lowerBound >= y && v.upperBound <= q
            }) else { continue }
            moved.removeAll { intersects($0.0, $0.1) }
            matches.removeAll { i, j in
                let u = before[i].range, v = after[j].range
                guard intersects(u, v) else { return false }
                // Preserve existing highlights beside a shared prefix or
                // suffix on this same task, never between different slots.
                guard clipped, let k = run.old.firstIndex(where: { $0.body.endIndex > u.lowerBound })
                else { return true }
                let left = run.old[k].body, right = run.new[k].body
                guard left.startIndex <= u.lowerBound, u.upperBound <= left.endIndex,
                      right.startIndex <= v.lowerBound, v.upperBound <= right.endIndex else { return true }
                return !left[..<u.lowerBound].utf8.elementsEqual(right[..<v.lowerBound].utf8)
                    && !left[u.upperBound...].utf8.elementsEqual(right[v.upperBound...].utf8)
            }
            let lo = cuts.firstIndex { $0.0.upperBound > x || $0.1.upperBound > y } ?? cuts.endIndex
            let hi = cuts[lo...].firstIndex { $0.0.lowerBound >= p && $0.1.lowerBound >= q } ?? cuts.endIndex
            headers.append((p..<p, q..<q))
            cuts.replaceSubrange(lo..<hi, with: headers)
        }
    }

    // For a verified numbered rotation at the start of the draft,
    // no token alignment is needed if everything after it is identical.
    // The first task in either draft only serves as a quick filter.
    static func numberedChoices(_ a: String, _ b: String) throws -> [DraftReview.Change]? {
        func startsWithID(_ text: String) -> Bool {
            guard let label = rowNumber(text[...]) else { return false }
            let tail = text[label.endIndex...]
            guard tail.first == ":" || isListMark(tail) else { return false }
            let first = tail.dropFirst(tail.first == ":" ? 3 : 1).prefix(64).prefix { !$0.isNewline }
            return numberedTask(first)
        }
        guard a.utf8.count == b.utf8.count, a.utf8.count <= taskByteLimit,
              a.first?.isNumber == true, startsWithID(a) || startsWithID(b),
              let run = try taskRuns(a, b).first, run.start == 0, !run.numbered.isEmpty,
              let p = run.old.last?.body.endIndex, let q = run.new.last?.body.endIndex,
              a.utf8[p...].elementsEqual(b.utf8[q...]) else { return nil }
        let choices = run.choices()
        return choices.count <= DraftReview.groupLimit ? choices : nil
    }

    // Even when two tasks share the same digit, e.g. Room 1 and Gate 1,
    // it must lie on a changed row. Look beside each edit, stopping at
    // the next edit or line break. A fixed label has no preceding letter.
    private static func mightMoveNumber(_ a: String, _ edits: [DraftReview.Change]) -> Bool {
        if edits.contains(where: { $0.2 == .number }) { return true }
        var start = a.startIndex
        for i in edits.indices {
            let part = edits[i].0
            let end = i + 1 == edits.count ? a.endIndex : edits[i + 1].0.lowerBound
            let rest = a[part.upperBound..<end].prefix { !$0.isNewline }
            if rest.unicodeScalars.contains(where: ReviewDetails.isDigit) { return true }
            var digit = false
            for c in a[start..<part.lowerBound].reversed() {
                if c.isNewline { break }
                if digit && c.isLetter { return true }
                if c.isNumber { digit = true }
            }
            start = part.upperBound
        }
        return false
    }

    // A short task can resemble a unit after HH:mm. Token matching can
    // then move an unchanged time to a different row. Repair only an
    // isolated, verified rotation. For numbered cycles assign each
    // task to a single decision so the same cue reaches every slot.
    // Never reach into a neighboring edit.
    static func protectTaskTimes(
        _ a: String, _ b: String,
        _ changes: inout [DraftReview.Change]
    ) throws {
        guard max(a.utf8.count, b.utf8.count) <= taskByteLimit else { return }
        func clock(_ part: DraftReview.Change) -> Bool {
            guard part.2 == .number else { return false }
            let u = a.utf8[part.0], v = b.utf8[part.1]
            // A replacement of 15:00 by 16:00 cannot be a moved task.
            // The label either travels with a line break, or is identical
            // at the start of the two choices for a complete row.
            guard (6...scheduleLimit).contains(max(u.count, v.count)), u.contains(58) || v.contains(58) else { return false }
            if a[part.0].contains(where: \.isNewline) || b[part.1].contains(where: \.isNewline) { return true }
            return changes.count > 1 && u.prefix(5).contains(58) && u.prefix(6).elementsEqual(v.prefix(6))
        }
        guard let first = changes.first, let last = changes.last,
              a.utf8[first.0.lowerBound..<last.0.upperBound].contains(where: {
                  (10...13).contains($0) || $0 == 0xc2 || $0 == 0xe2
              }), mightMoveNumber(a, changes) else { return }
        var start = 0
        for run in try taskRuns(a, b) {
            let x = run.old[0].header.lowerBound, y = run.new[0].header.lowerBound
            guard !run.numbered.isEmpty || a.utf8[run.old[0].header].contains(58),
                  let p = run.old.last?.body.endIndex, let q = run.new.last?.body.endIndex,
                  let i = changes[start...].firstIndex(where: { $0.0.upperBound > x || $0.1.upperBound > y })
            else { continue }
            let j = changes[i...].firstIndex { $0.0.lowerBound >= p && $0.1.lowerBound >= q } ?? changes.count
            guard i < j, !run.numbered.isEmpty || changes[i..<j].contains(where: clock),
                  changes[i].0.lowerBound >= x, changes[i].1.lowerBound >= y,
                  changes[j - 1].0.upperBound <= p, changes[j - 1].1.upperBound <= q else { continue }

            // Both boundaries must agree within their unchanged gaps.
            let left = i == 0 ? a.startIndex : changes[i - 1].0.upperBound
            let right = i == 0 ? b.startIndex : changes[i - 1].1.upperBound
            let endA = j == changes.count ? a.endIndex : changes[j].0.lowerBound
            let endB = j == changes.count ? b.endIndex : changes[j].1.lowerBound
            guard a.utf8[left..<x].elementsEqual(b.utf8[right..<y]),
                  a.utf8[p..<endA].elementsEqual(b.utf8[q..<endB]) else { continue }

            let decisions = run.choices()
            guard changes.count - (j - i) + decisions.count <= DraftReview.groupLimit else { continue }
            changes.replaceSubrange(i..<j, with: decisions)
            start = i + decisions.count
        }
    }

    // Only one decision may control the complete difference on each
    // moved row. Never join matching words across distinct lists.
    fileprivate static func taskMoves(_ edits: [DraftReview.Edit]) throws -> [DraftReview.TaskMove] {
        guard let first = edits.first else { return [] }
        let a = first.original.base, b = first.proposed.base
        guard max(a.utf8.count, b.utf8.count) <= taskByteLimit else { return [] }
        let runs = try taskRuns(a, b)
        guard !runs.isEmpty else { return [] }
        // A title can span more than one line. Exclude every line it
        // touches, and require identical line breaks in every choice.
        var owner = [Int: Int]()
        for edit in edits {
            let first = edit.line - 1
            let breaks = Array(edit.original.lazy.filter(\.isNewline))
            guard breaks.elementsEqual(edit.proposed.lazy.filter(\.isNewline)) else { return [] }
            if breaks.isEmpty, owner[first] == nil {
                owner[first] = edit.id
            } else {
                for i in first...(first + breaks.count) { owner[i] = -1 }
            }
        }
        func inspect(_ run: TaskRun) -> [DraftReview.TaskMove] {
            let before = run.old, after = run.new
            var moves = [DraftReview.TaskMove]()
            for i in before.indices {
                let j = run.destinations[i]
                if i == j {
                    guard owner[run.start + i] == nil else { return [] }
                    continue
                }
                let cue = run.details(i)
                guard let source = owner[run.start + i], let dest = owner[run.start + j], source >= 0, dest >= 0,
                      edits[source].details == cue, edits[dest].details == cue,
                      edits[source].original.startIndex >= before[i].body.startIndex,
                      edits[source].original.endIndex <= before[i].body.endIndex,
                      edits[dest].proposed.startIndex >= after[j].body.startIndex,
                      edits[dest].proposed.endIndex <= after[j].body.endIndex else { return [] }
                moves.append(.init(originalID: source, proposedID: dest))
            }
            return moves
        }
        let result = runs.flatMap(inspect)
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
                  taskRotation(old, new) != nil else { return nil }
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
