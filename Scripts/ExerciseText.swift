import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Compile with the core sources. A bounded replay of interactive editing,
/// including long pastes, mixed scripts, invalid JSON and cancelled previews.
/// Uses synthetic data only. Does not start the GUI or read preferences.
@main
struct ExerciseText {
    struct Replay {
        var samples = 0, cancelled = 0, bytes = 0
        var longest: UInt64 = 0

        mutating func edit() async throws {
            let step = samples
            let count = step % 60 < 3 ? 4_000 : (step % 127 + 1)
            let newline = ["\n", "\r\n", "\r", "\u{2028}", "\u{85}", "\u{b}", "\u{c}", "\u{2029}"][step % 8]
            let word = ["👩🏽‍💻", "测试", "déjà", "cafe\u{301}", "العربية", "नमस्ते", "한글"][step % 7]
            // Rotate between cleaning from the start, reusing an unchanged
            // paste and resuming at a dirty suffix after many clean lines.
            let mode = step % 3
            let label = mode == 0 ? "Draft \(step) \(word)" : "Draft \(step)-\(word)"
            let input: String
            var expected = label + "\n"
            if step % 80 == 44 {
                // Preserve new lines between and after long, identical blocks.
                let rows = (0..<96).map { "\($0) \(word) draft" }
                let gap = ["\n", "\r\n", "\u{2028}", "\u{85}"][(step / 80) % 4]
                let block = rows.joined(separator: gap) + gap
                let copies = String(repeating: block, count: 16)
                input = copies + label + gap + copies + "End"
                expected = (rows + [label, "End"]).joined(separator: "\n")
            } else if step % 72 == 31 {
                // A repeated heading precedes similar, yet distinct long rows.
                let width = [128, 2_048, 65_536][(step / 72) % 3]
                let common = word + String(repeating: "x", count: width)
                let rows = (0..<4).map { common + String($0) }
                let gap = ["\n", "\r\n", "\u{2028}", "\u{85}"][(step / 72) % 4]
                input = (rows + rows.reversed()).map { "Seed" + gap + $0 }.joined(separator: gap)
                expected = (["Seed"] + rows).joined(separator: "\n")
            } else if mode == 0 {
                input = String(repeating: "\tDraft  \(step)   \(word)  " + newline, count: count)
            } else {
                let clean = String(repeating: label + "\n", count: count)
                input = mode == 1 ? clean : clean + "\u{3000}" + label + "\t \u{a0}" + newline
            }
            let json = #"{"value":"\#(word)","n":\#(step),"n":-0.12000000000000000000001,"empty":[]}"#
            let start = DispatchTime.now().uptimeNanoseconds
            let result = try TextPipeline([.cleanSpacing, .uniqueLines]).apply(to: input)
            guard result.utf8.elementsEqual(expected.utf8) else { throw ReplayError.mismatch(step) }
            let joined = try TextTool.joinLines.apply(to: "draft" + newline + "notes" + newline + newline + label)
            guard joined.utf8.elementsEqual(("draft notes\n\n" + label).utf8) else { throw ReplayError.mismatch(step) }
            if step % 7 == 3 {
                let items = ["1. Draft", "2、设计", "３) Notes", "1２. first", "2三、draft", "3️⃣) next"]
                let list = try TextTool.joinLines.apply(to: items.joined(separator: newline) + newline)
                guard list.utf8.elementsEqual(items.joined(separator: "\n").utf8) else { throw ReplayError.mismatch(step) }
            }
            if step % 17 == 2 {
                // Wide ordinals at a paragraph start. Marks on a following
                // comma stop it from attaching as plain punctuation.
                let rows = ["𝟘𝟘𝟙）三脚架", "𝟘𝟘𝟚）布光", "𝟘𝟘𝟛）收尾"]
                let mark = String(repeating: "\u{301}", count: step % 127 + 1)
                let tail = "," + mark + word
                let raw = ([label, ""] + rows + ["", "Lead", tail]).joined(separator: newline)
                let expected = ([label, ""] + rows + ["", "Lead " + tail]).joined(separator: "\n")
                guard try TextTool.joinLines.apply(to: raw).utf8.elementsEqual(expected.utf8)
                else { throw ReplayError.mismatch(step) }
            }
            if step % 41 == 7 {
                let width = [1_023, 1_024, 1_025][(step / 41) % 3]
                let row = String(repeating: "𝟙", count: width) + "3️⃣) " + word
                let list = try TextTool.joinLines.apply(to: "Lead" + newline + row)
                guard list.utf8.elementsEqual(("Lead\n" + row).utf8) else { throw ReplayError.mismatch(step) }
            }
            let formatted = try TextTool.formatJSON.apply(to: json)
            guard try TextTool.formatJSON.apply(to: formatted).utf8.elementsEqual(formatted.utf8),
                  formatted.contains("-0.12000000000000000000001") else { throw ReplayError.mismatch(step) }
            do {
                _ = try TextTool.formatJSON.apply(to: String(json.dropLast()))
                throw ReplayError.mismatch(step)
            } catch is JSONIssue {}
            if step % 43 == 12 {
                let index = step / 43
                let width = [247, 254, 257, 16_380, 16_384, 16_388][index % 6] + (index / 6) % 8
                let separator = ["\u{85}", "\u{2028}", "\u{2029}"][index % 3]
                let run = String(repeating: "x", count: width)
                let quoted = "\"" + run + #"\t\""# + separator + word + "\""
                let canonical = "[\n  " + quoted + "\n]"
                let input = "[\n  " + quoted + "\r]"
                guard try TextTool.formatJSON.apply(to: input).utf8.elementsEqual(canonical.utf8),
                      try TextTool.formatJSON.apply(to: quoted).utf8.elementsEqual(quoted.utf8)
                else { throw ReplayError.mismatch(step) }
                do {
                    _ = try TextTool.formatJSON.apply(to: quoted + "?")
                    throw ReplayError.mismatch(step)
                } catch let issue as JSONIssue {
                    guard issue.reason == .trailingInput, issue.line == 2, issue.column == word.count + 2,
                          issue.utf8Offset == quoted.utf8.count, issue.utf16Offset == quoted.utf16.count
                    else { throw ReplayError.mismatch(step) }
                }
            }
            if step.isMultiple(of: 10) {
                let pending = Task {
                    // The cancellation must reach the tool, not a suspension
                    // before it. Cycle through every public entry point.
                    withUnsafeCurrentTask { $0?.cancel() }
                    let tools = TextTool.allCases
                    return try tools[(step / 10) % tools.count].apply(to: json)
                }
                do { _ = try await pending.value; throw ReplayError.mismatch(step) }
                catch is CancellationError { cancelled += 1 }
            }
            longest = max(longest, DispatchTime.now().uptimeNanoseconds - start)
            bytes += input.utf8.count
            samples += 1
        }

        func report(_ elapsed: Int, final: Bool) {
            var measurement = rusage()
            #if canImport(Darwin)
            getrusage(RUSAGE_SELF, &measurement)
            let peakKiB = measurement.ru_maxrss / 1024
            #elseif canImport(Glibc)
            getrusage(Int32(RUSAGE_SELF.rawValue), &measurement)
            let peakKiB = measurement.ru_maxrss
            #else
            let peakKiB = 0
            #endif
            let line = "\(final ? "PASS" : "RUN") elapsed_s=\(elapsed) edits=\(samples) cancelled=\(cancelled) input_bytes=\(bytes) peak_KiB=\(peakKiB) longest_us=\(longest / 1000)\n"
            FileHandle.standardOutput.write(Data(line.utf8))
        }
    }

    enum ReplayError: Error { case mismatch(Int) }

    static func main() async throws {
        let start = ContinuousClock.now
        var replay = Replay()
        let arguments = CommandLine.arguments.dropFirst()
        if arguments == ["--check"] {
            // A fixed number of edits makes CI coverage independent of speed.
            for _ in 0..<210 { try await replay.edit() }
            replay.report(Int(start.duration(to: .now).components.seconds), final: true)
            return
        }
        guard arguments.count == 1, let value = arguments.first, let seconds = Int(value),
              (1...86_400).contains(seconds) else {
            let help = arguments == ["--help"] || arguments == ["-h"]
            let stream = help ? FileHandle.standardOutput : FileHandle.standardError
            stream.write(Data("Usage: exercise-text --check | SECONDS (1...86400)\n".utf8))
            exit(help ? 0 : 64)
        }
        let stop = start + .seconds(seconds)
        var nextReport = start
        while ContinuousClock.now < stop {
            try await replay.edit()
            let now = ContinuousClock.now
            if now >= nextReport {
                replay.report(Int(start.duration(to: now).components.seconds), final: false)
                nextReport = now + .seconds(300)
            }
            // Four edits per second models typing without saturating a CPU core.
            try await Task.sleep(until: min(stop, now + .milliseconds(250)), clock: .continuous)
        }
        replay.report(Int(start.duration(to: .now).components.seconds), final: true)
    }
}
