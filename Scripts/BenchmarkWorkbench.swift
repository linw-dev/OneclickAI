import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

#if !HISTORICAL_JSON_SELECTION
// Keep the v1.6.0 range lookup in the benchmark only. Earlier revisions
// compile their own implementation so the archived fixtures remain comparable.
extension JSONIssue {
    /// Jump to the parser's byte offset instead of walking the whole document
    /// again. Convert just the affected span into TextKit's UTF-16 coordinates.
    func selection(in text: String) async -> NSRange? {
        let bytes = text.utf8
        guard !Task.isCancelled,
              let cursor = bytes.index(bytes.startIndex, offsetBy: utf8Offset, limitedBy: bytes.endIndex)
        else { return nil }
        if cursor == bytes.endIndex { return NSRange(location: utf16Offset, length: 0) }
        // For a trailing comma the parser points at the closing bracket.
        // Only JSON's four ASCII whitespace bytes may intervene.
        if reason == .trailingComma {
            guard bytes[cursor] == 93 || bytes[cursor] == 125 else { return nil }
            var position = cursor
            var remaining = 16_384
            while position > bytes.startIndex {
                let previous = bytes.index(before: position)
                switch bytes[previous] {
                case 9, 10, 13, 32: position = previous
                case 44:
                    let distance = bytes.distance(from: previous, to: cursor)
                    guard distance <= utf16Offset else { return nil }
                    return NSRange(location: utf16Offset - distance, length: 1)
                default: return nil
                }
                remaining -= 1
                if remaining == 0 {
                    if Task.isCancelled { return nil }
                    remaining = 16_384
                }
            }
            return nil
        }
        guard let start = String.Index(cursor, within: text) else {
            // A combining mark immediately after a quote can be the first
            // invalid scalar. Reveal its cluster, not an unrelated next word.
            guard cursor.samePosition(in: text.unicodeScalars) != nil else { return nil }
            return (text as NSString).rangeOfComposedCharacterSequence(at: cursor.utf16Offset(in: text))
        }
        var end = text.index(after: start)
        if reason == .value, text[start].isLetter {
            while end < text.endIndex {
                let c = text[end]
                guard c.isLetter || c.isNumber || c == "_" else { break }
                if Task.isCancelled { return nil }
                text.formIndex(after: &end)
            }
        }
        return NSRange(location: utf16Offset, length: text[start..<end].utf16.count)
    }
}
#endif

/// Compile this harness twice against the real sources. Fixture construction,
/// process startup and output checks are outside each measurement.
@main
enum BenchmarkWorkbench {
    private static let warmups = 3
    private static let trials = 21

    private static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }

    private static func report(_ name: String, _ bytes: Int, _ samples: [UInt64],
                               edits: Int? = nil, peak: Int? = nil) {
        let times = samples.dropFirst(warmups).sorted()
        precondition(times.count == trials)
        // Nearest-rank p95 and the median, without rounding to milliseconds.
        let values = [name, String(bytes), String(times.count), String(times[10]), String(times[19]),
                      edits.map(String.init) ?? "", peak.map(String.init) ?? ""]
        print(values.joined(separator: ","))
    }

    private static func diagnose(_ source: String) async throws -> JSONIssue {
        do {
            _ = try TextTool.formatJSON.apply(to: source)
            fatalError("Invalid fixture accepted")
        } catch let issue as JSONIssue {
            return issue
        }
    }

    // Preserve the original separation between parser and range lookup.
    // Only the parser is still part of the shipped library.
    @MainActor
    private static func diagnostic(_ name: String, prefix: String, token: String, suffix: String) async throws {
        let input = Array((prefix + token + suffix).utf8)
        let expected = NSRange(location: prefix.utf16.count, length: token.utf16.count)
        var parse = [UInt64](), locate = [UInt64](), combined = [UInt64]()
        for _ in 0..<(warmups + trials) {
            // Avoid reusing a String's cached UTF-16 index between trials.
            let source = String(decoding: input, as: UTF8.self)
            let start = now()
            let issue = try await diagnose(source)
            let middle = now()
            let selection = await issue.selection(in: source)
            let end = now()
            precondition(selection == expected && issue.reason == (token == "," ? .trailingComma : .value))
            parse.append(middle - start)
            locate.append(end - middle)
            combined.append(end - start)
        }
        report(name + "_diagnose", input.count, parse)
        report(name + "_locate", input.count, locate)
        report(name + "_total", input.count, combined)
    }

    private static func review(_ name: String, _ original: String, _ revision: String,
                               measurePreview: Bool = false, keepingFlagged expected: String? = nil) async throws {
        var durations = [UInt64](), ready = [UInt64]()
        let originalBytes = Array(original.utf8), revisionBytes = Array(revision.utf8)
        var count: Int?
        for _ in 0..<(warmups + trials) {
            // Each review starts with independent buffers and fresh UTF-16 indices.
            var source = String(decoding: originalBytes, as: UTF8.self)
            var target = String(decoding: revisionBytes, as: UTF8.self)
            if name == "review_equal_copy" {
                let separate = source.withUTF8 { left in
                    target.withUTF8 { right in left.baseAddress != right.baseAddress }
                }
                precondition(separate)
            }
            let start = now()
            let result = try await DraftReview.compare(source, target)
            let end = now()
            guard let result else { fatalError("Review skipped") }
            let proposal = result.preview(rejecting: [])
            let finished = now()
            if let count { precondition(result.edits.count == count) }
            count = result.edits.count
            let none = Set(result.edits.indices)
            let rejected = result.preview(rejecting: none)
            precondition(proposal.text.utf8.elementsEqual(revision.utf8))
            precondition(rejected.text.utf8.elementsEqual(original.utf8))
            precondition(proposal.ranges.count == result.edits.count && rejected.ranges.count == result.edits.count)
            for edit in result.edits {
                let accepted = Range(proposal.ranges[edit.id], in: proposal.text)!
                let kept = Range(rejected.ranges[edit.id], in: rejected.text)!
                precondition(proposal.text[accepted].utf8.elementsEqual(edit.proposed.utf8))
                precondition(rejected.text[kept].utf8.elementsEqual(edit.original.utf8))
            }
            if let expected {
                // Different groupings may still produce the same mixed result.
                // Verify the bytes after both timers, including every warmup.
                #if LEGACY_GROUPED_REVIEW
                fatalError("Flagged previews require v1.3.0 or later")
                #else
                let flagged = result.edits.filter { !$0.details.isEmpty }.map(\.id)
                precondition(result.preview(rejecting: Set(flagged)).text.utf8.elementsEqual(expected.utf8))
                #endif
            }
            durations.append(end - start)
            ready.append(finished - start)
        }
        report(name, original.utf8.count, durations, edits: count)
        // Include the proposed text and all UTF-16 ranges needed by a client.
        // No window, layout or drawing is involved in this measurement.
        if measurePreview { report(name + "_preview", original.utf8.count, ready, edits: count) }
    }

    private static func compareNotes() async throws {
        // Vary line contents and place the same change at different positions.
        // Editing both ends controls for the cost of comparing the full document.
        let areas = ["Design", "Research", "Support", "QA", "Release"]
        let updates = ["已完成校对", "等待反馈", "修改会议记录", "准备下一版"]
        let notes = (1...1_200).map { i in
            "- #\(i) \(areas[i % areas.count]) · \(updates[i % updates.count]) · \(i % 23):30 👋\r\n"
        }
        let before = "Share the draft at 15:00.\r\n", after = "Share the draft at 16:00.\r\n"
        for (name, position) in [("head", 0), ("middle", notes.count / 2), ("tail", notes.count)] {
            let prefix = notes.prefix(position).joined(), suffix = notes.dropFirst(position).joined()
            try await review("notes_" + name, prefix + before + suffix, prefix + after + suffix, measurePreview: true)
        }
        let body = notes.joined()
        try await review("notes_both_ends", before + body + before, after + body + after, measurePreview: true)
    }

    private static func compareCopies() async throws {
        // A Swift client may check two separately loaded copies. Do not let
        // identical storage short-circuit the byte comparison. Change one
        // detail at the end as a control for the equality fast path.
        let body = String(repeating: "Please review the draft.\n今天交付草稿。\n", count: 2_500)
        let original = body + "Start at 15:00."
        try await review("review_equal_copy", original, original)
        try await review("review_changed_tail", original, body + "Start at 16:00.", measurePreview: true)
    }

    private static func transform(_ name: String, tools: [TextTool], input: String, expected: String,
                                  measurePeak: Bool = false) throws {
        var durations = [UInt64]()
        let pipeline = TextPipeline(tools)
        for _ in 0..<(warmups + trials) {
            if input.utf8.count < 128 {
                // A short paste can take just two or three clock ticks. Time
                // a batch and report its mean per call as one sample.
                var bytes = 0
                let start = now()
                for _ in 0..<1_024 {
                    bytes += try pipeline.apply(to: input).utf8.count
                }
                let end = now()
                let checked = try pipeline.apply(to: input)
                precondition(bytes == expected.utf8.count * 1_024 && checked.utf8.elementsEqual(expected.utf8))
                durations.append((end - start + 512) / 1_024)
            } else {
                let start = now()
                let result = try pipeline.apply(to: input)
                let end = now()
                precondition(result.utf8.elementsEqual(expected.utf8))
                durations.append(end - start)
            }
        }
        report(name, input.utf8.count, durations, peak: measurePeak ? peakKiB() : nil)
    }

    // Includes the Swift process, input, output and every trial in this process.
    // Darwin reports bytes and Linux reports KiB. Leave an unavailable peak blank.
    private static func peakKiB() -> Int? {
        #if canImport(Darwin)
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0, usage.ru_maxrss >= 1_024 else { return nil }
        return Int(exactly: usage.ru_maxrss / 1_024)
        #elseif os(Linux) && canImport(Glibc)
        var usage = rusage()
        guard getrusage(Int32(RUSAGE_SELF.rawValue), &usage) == 0, usage.ru_maxrss > 0 else { return nil }
        return Int(exactly: usage.ru_maxrss)
        #else
        return nil
        #endif
    }

    private static func offline() throws {
        let lines = String(repeating: "今天交付\n设计文稿。\n\n", count: 50_000)
        let paragraphs = String(repeating: "今天交付设计文稿。\n\n", count: 49_999) + "今天交付设计文稿。"
        try transform("join_cjk", tools: [.joinLines], input: lines, expected: paragraphs)

        let mixed = String(repeating: "Please send\nthe draft.\n今天交付\n设计文稿。\n\n", count: 40_000)
        let merged = String(repeating: "Please send the draft.今天交付设计文稿。\n\n", count: 39_999)
        try transform("join_mixed", tools: [.joinLines], input: mixed,
                      expected: merged + "Please send the draft.今天交付设计文稿。")

        let notes = String(repeating: "\tDaily   note\r\n  新稿   👋  \r\n", count: 40_000)
        try transform("clean_unique", tools: [.cleanSpacing, .uniqueLines], input: notes,
                      expected: "Daily note\n新稿 👋\n")

        // Stress only. Each line extends the same grapheme. Comparing the two
        // sizes makes repeated scans of the accumulated grapheme visible.
        for count in [800, 3_200] {
            let marks = String(repeating: "\n\u{301}", count: count)
            let joined = String(repeating: "\u{301}", count: count)
            try transform("stress_marks_\(count)", tools: [.joinLines],
                          input: "甲" + marks + "\nnext", expected: "甲" + joined + "next")
        }
    }

    // Check actual decisions outside the timer. Counting edits alone misses
    // alignments that shift a name or amount into a neighboring change.
    private static func checkChoices(_ count: Int, _ draft: (Set<Int>) -> String) async throws {
        let original = draft(Set(0..<count)), revision = draft([])
        guard let result = try await DraftReview.compare(original, revision) else {
            fatalError("Review skipped")
        }
        precondition(result.edits.count == count)
        for mask in 0..<(1 << count) {
            let kept = Set((0..<count).filter { mask & (1 << $0) != 0 })
            precondition(result.preview(rejecting: kept).text.utf8.elementsEqual(draft(kept).utf8))
        }
    }

    private static func extended() async throws {
        func brief(_ time: String, _ amount: String, _ host: String,
                   _ first: String = "", _ second: String = "") -> String {
            "Call at \(time) CET for the product review.\r\n" + first +
            "Approved budget \(amount) before local tax.\r\n" + second +
            "See the plan at https://\(host).example.invalid/specs\r\n"
        }
        func fields(_ kept: Set<Int>, _ first: String = "", _ second: String = "") -> String {
            brief(kept.contains(0) ? "15:00" : "16:00",
                  kept.contains(1) ? "USD1200.00" : "USD1450.00",
                  kept.contains(2) ? "draft" : "final", first, second)
        }
        try await checkChoices(3) { fields($0) }
        try await review("review_fields", fields([0, 1, 2]), fields([]))

        // Spread the same three fields across two blocks of meeting notes.
        let notes = (1...1_000).map { "- Item \($0) · 评审记录已归档 · Team \($0 % 7) · status open\r\n" }
        let first = notes.prefix(500).joined(), second = notes.suffix(500).joined()
        // v1.2.0 groups each of the following long fixtures into one choice.
        // The review() checks for both full drafts still apply there.
        #if !LEGACY_GROUPED_REVIEW
        try await checkChoices(3) { fields($0, first, second) }
        #endif
        try await review("review_distant_fields", fields([0, 1, 2], first, second), fields([], first, second))

        // Nearby copies of each changed name make local matching ambiguous.
        let body = " (Alex opened this request).\r\n" + first + second + "Reviewer: "
        let tail = " (Sam will send the minutes).\r\n"
        func owners(_ kept: Set<Int>) -> String {
            let owner = kept.contains(0) ? "Alex" : "Dana"
            let reviewer = kept.contains(1) ? "Sam" : "Jo"
            return "Owner: " + owner + body + reviewer + tail
        }
        #if !LEGACY_GROUPED_REVIEW
        try await checkChoices(2, owners)
        #endif
        try await review("review_repeated_words", owners([0, 1]), owners([]))

        // An extra space can accompany a unit change. Keep unchanged
        // wording, a compact size and a nearby repeat as separate controls.
        let paragraph = "Please confirm delivery by Friday. 如需改期，请联系门店。\r\n"
        let appendix = " parcel. " + String(repeating: paragraph, count: 1_500) + " Report: "
        for (name, x, y, u, v) in [
            ("temperature", "Send", "Ship", "25°C", "25 °F"),
            ("weight", "Send", "Ship", "25 kg", "25lb"),
            ("phrase", "May shipment", "June delivery", "red coat", "blue bag"),
            ("word", "Send", "Ship", "now", "later"),
            ("dimensions", "Send", "Ship", "4 x 6 cm", "4 x 6mm")
        ] {
            func note(_ kept: Set<Int>) -> String {
                (kept.contains(0) ? x : y) + appendix + (kept.contains(1) ? u : v) + "."
            }
            #if !LEGACY_VALUE_GROUPS
            try await checkChoices(2, note)
            #endif
            try await review("review_distant_" + name, note([0, 1]), note([]))
        }

        // Move a single time in a list of short lines. LF and CRLF are
        // controls for the same edit with Unicode-only line separators.
        for (label, gap) in [("lf", "\n"), ("crlf", "\r\n"), ("nel", "\u{85}"),
                             ("ls", "\u{2028}"), ("ps", "\u{2029}")] {
            let head = String(repeating: "draft" + gap, count: 7_000)
            let tail = String(repeating: gap + "note", count: 3_000)
            try await review("review_break_" + label, head + "07:35" + tail, head + "06:00" + tail,
                             measurePreview: true)
            if label == "lf" || label == "ls" {
                let items = (1_001...8_000).map { "SKU-\($0)" + gap }.joined()
                let bins = (1_001...4_000).map { gap + "仓位\($0)" }.joined()
                try await review("review_inventory_" + label, items + "07:35" + bins, items + "06:00" + bins,
                                 measurePreview: true)
            }
        }

        let field = "\"" + String(repeating: "abcdefghijklmnop", count: 64) + "\""
        try await diagnostic("json_late", prefix: "[" + String(repeating: " \t\n" + field + ",", count: 1024) + "3",
                             token: ",", suffix: "\n]")

        let clean = String(repeating: "设计稿已核对，今天交付。\n", count: 40_000)
        try transform("clean_cjk_ready", tools: [.cleanSpacing], input: clean, expected: clean)
    }

    static func main() async throws {
        switch CommandLine.arguments.last {
        case "unique":
            // Keep this one case in a fresh process for comparable peak RSS.
            var lines = ""
            lines.reserveCapacity(4_000_000)
            for index in 1_000_000..<1_500_000 { lines += "\(index)\n" }
            try transform("unique_500k", tools: [.uniqueLines], input: lines, expected: lines, measurePeak: true)
        case "duplicates":
            // Same 500,000 numeric lines and 4 MB as the distinct case, in a fresh process.
            let batch = (1_000_000..<1_001_000).map { "\($0)\n" }.joined()
            try transform("unique_repeated_500k", tools: [.uniqueLines],
                          input: String(repeating: batch, count: 500), expected: batch, measurePeak: true)
        case "extended":
            try await extended()
        case "filter", "review":
            // Use the same constructed text and expected result as the pipe benchmark.
            // Parsing the synthetic fixture is outside the timed interval.
            let data = FileHandle.standardInput.readDataToEndOfFile()
            let fields = try JSONDecoder().decode([String].self, from: data)
            guard fields.count == 4 else { fatalError("Invalid benchmark fixture") }
            if CommandLine.arguments.last == "review" {
                try await review(fields[0], fields[1], fields[2], measurePreview: true, keepingFlagged: fields[3])
            } else {
                guard let tool = TextTool(rawValue: fields[1]) else { fatalError("Unknown tool") }
                try transform(fields[0], tools: [tool], input: fields[2], expected: fields[3])
            }
        case "editor":
            try await diagnostic("json_short", prefix: "[1", token: ",", suffix: "\r\n]")
            try await diagnostic("json_ascii", prefix: "[" + String(repeating: "\"entry\",", count: 200_000) + "3",
                                 token: ",", suffix: "\n]")
            try await diagnostic("json_cjk", prefix: "[" + String(repeating: "\"測試預覽\",\n", count: 100_000) + "4",
                                 token: ",", suffix: " \t\r\n]")
            try await diagnostic("json_mixed", prefix: "[" + String(repeating: "\"工位 👩🏽‍💻 cafe\u{301}\",\n", count: 30_000),
                                 token: "truX", suffix: "]")
            try await review("sentence", "Send the draft by Friday.", "Share the prototype by Monday.")
            let gap = String(repeating: "word ", count: 100) + "\n"
            try await review("review_sparse", String(repeating: "old " + gap, count: 256),
                             String(repeating: "new " + gap, count: 256))
            let body = String(repeating: "单", count: 40_000)
            try await review("review_cjk", "甲\(body)乙", "丙\(body)丁")
            try await compareCopies()
            try await compareNotes()
            try offline()
        default:
            fatalError("Use make benchmark-workbench")
        }
    }
}
