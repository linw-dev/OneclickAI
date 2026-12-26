import AppKit
import Foundation
import NaturalLanguage
import OneclickReview
import Testing
@testable import OneclickAI

/// Median per call, in microseconds. Consume the output on every iteration.
private func medianTime<T: Equatable>(iterations: Int, expected: T, run: () -> T) -> Double {
    precondition(run() == expected)
    var samples = [Double]()
    for _ in 0..<11 {
        let start = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<iterations {
            precondition(run() == expected)
        }
        let nanoseconds = DispatchTime.now().uptimeNanoseconds - start
        samples.append(Double(nanoseconds) / Double(iterations) / 1_000)
    }
    return samples.sorted()[samples.count / 2]
}

private struct SelectionOutput: Equatable {
    let selection: PreparedSelection
    let language: String?
}

/// Check text, segments, normalization and the send/ignore decision every time.
/// Language is checked separately on the path that requests metadata.
private func comparableSelection(_ input: String, original: Bool, languageRequested: Bool) -> SelectionOutput {
    if !original {
        var value = SelectionPreprocessor().prepare(input)
        value.ignoreReason = nil
        return .init(selection: value, language: languageRequested ? value.detectedLanguage : nil)
    }
    // The 5e6ad92 preprocessor's plain-prose branch. Each fixture contains a
    // space, so looksLikeIdentifier always returns at its first condition.
    let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
    precondition(!trimmed.isEmpty && trimmed.contains(" "))
    let collapsed = trimmed.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(collapsed)
    let language = recognizer.dominantLanguage?.rawValue ?? "und"
    precondition(!language.isEmpty)
    let ignore = collapsed.isEmpty || collapsed.count > 12_000 ||
        collapsed.unicodeScalars.allSatisfy { CharacterSet.punctuationCharacters.contains($0) }
    let selection = PreparedSelection(text: collapsed, segments: [], wasNormalized: false,
                                      shouldIgnore: ignore, ignoreReason: nil)
    return .init(selection: selection, language: languageRequested ? language : nil)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkSelection() {
    let english = "Please share the updated prototype before the design review on Friday."
    let chinese = "请在周五的设计评审前，把更新后的 PDF 原型发给同事。"
    let paragraphs = [3, 160, 3_600].map { Array(repeating: english, count: $0).joined(separator: " ") }
        + [8, 400, 9_000].map { String(repeating: chinese, count: $0) }
    for text in paragraphs {
        // Recreate the selected string on each invocation. A reused String may
        // already have cached UTF-16 indices after the first length check.
        let bytes = Array(text.utf8)
        func input() -> String { String(decoding: bytes, as: UTF8.self) }
        let expected = comparableSelection(text, original: true, languageRequested: true)
        precondition(expected.selection.text == text && expected.selection.shouldIgnore == (text.count > 12_000))
        let original = medianTime(iterations: text.count > 12_000 ? 1 : 8, expected: expected) {
            comparableSelection(input(), original: true, languageRequested: true)
        }
        let current = medianTime(iterations: text.utf8.count > 12_000 ? 30 : 500,
                                 expected: SelectionOutput(selection: expected.selection, language: nil)) {
            comparableSelection(input(), original: false, languageRequested: false)
        }
        let withMetadata = medianTime(iterations: 8, expected: expected) {
            comparableSelection(input(), original: false, languageRequested: true)
        }
        print(String(format: "Selection %d chars | old %.2f µs | agent %.2f µs (%.1fx) | with language %.2f µs (%.1fx)",
                     text.count, original, current, original / current, withMetadata, original / withMetadata))
    }
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkHistory() throws {
    let fixture = HistoryFixture()
    let items = (0..<100).map { fixture.item($0) }
    let suite = "benchmark.history." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = UserDefaultsStore(defaults: defaults)
    store.saveCodable(items, forKey: PreferenceKeys.historyRecords)
    let history = HistoryStore(store: store)
    for range in StatusMenuTrendRange.allCases {
        let expected = fixture.originalPoints(items, range: range, metric: .invocations)
        let original = medianTime(iterations: 3, expected: expected) {
            fixture.originalPoints(items, range: range, metric: .invocations)
        }
        let cold = medianTime(iterations: 100, expected: expected) {
            HistoryStatistics(items: items, range: range, now: fixture.now, calendar: fixture.calendar)
                .days.map { $0.counts[.invocations] }
        }
        let warm = medianTime(iterations: 1_000, expected: expected) {
            history.statistics(for: range, now: fixture.now, calendar: fixture.calendar)
                .days.map { $0.counts[.invocations] }
        }
        print(String(format: "History %2dd, 100 records | original %.2f µs | cold %.2f µs (%.1fx) | cached %.2f µs (%.1fx)",
                     range.dayCount, original, cold, original / cold, warm, original / warm))
    }
}

/// Contrast a new query and a redraw with unchanged search text. No typing
/// delay, preference I/O, network calls or SwiftUI rendering are timed here.
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkHistorySearch() async throws {
    let fixture = HistoryFixture()
    let records = (0..<100).map { index in
        var item = fixture.item(index)
        item.sourceText = String(repeating: "请发送原型。Friday design review.\n", count: 150)
        item.outputText = String(repeating: "Share the latest prototype. 🌱\n", count: 150)
        if index.isMultiple(of: 5) { item.outputText += "Pending" }
        return item
    }
    let query = HistorySearch.Query("pending", revision: 1)
    let expected = records.enumerated().compactMap { index, item in index.isMultiple(of: 5) ? item.id : nil }
    let original = medianTime(iterations: 1, expected: expected) {
        records.filter { item in
            item.applicationName.localizedCaseInsensitiveContains(query.text) ||
            item.agentName.localizedCaseInsensitiveContains(query.text) ||
            item.serviceName.localizedCaseInsensitiveContains(query.text) ||
            item.sourceText.localizedCaseInsensitiveContains(query.text) ||
            item.outputText.localizedCaseInsensitiveContains(query.text) ||
            item.notes.localizedCaseInsensitiveContains(query.text)
        }.map(\.id)
    }
    let result = try await HistorySearch.find(query, in: records)
    var samples = [Double]()
    for _ in 0..<11 {
        let start = DispatchTime.now().uptimeNanoseconds
        let match = try await HistorySearch.find(query, in: records)
        precondition(match.rows(in: records).map(\.id) == expected)
        samples.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000)
    }
    let retained = medianTime(iterations: 500, expected: expected) {
        result.rows(in: records).map(\.id)
    }
    print(String(format: "History search 100 records | v1.1 %.2f µs | fresh query %.2f µs | same query redraw %.2f µs",
                 original, samples.sorted()[5], retained))
}

/// The v1.2 workbench used to re-check the entire UTF-8 prefix on each
/// snapshot. Distinct buffers avoid giving the fast path a pointer shortcut.
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkWorkbenchText() {
    let original = String(repeating: "文档 设计提案 英文版👋  draft\n", count: 30_000)
    let copy = String(decoding: Array(original.utf8), as: UTF8.self)
    let longer = copy + "more"
    let reference = medianTime(iterations: 5, expected: true) { longer.utf8.starts(with: original.utf8) }
    let current = medianTime(iterations: 100, expected: true) { WorkbenchText.hasPrefix(longer, prefix: original) }
    let previousLines = medianTime(iterations: 2, expected: 30_001) {
        original.reduce(into: 1) { if $1.isNewline { $0 += 1 } }
    }
    let currentLines = medianTime(iterations: 5, expected: 30_001) { WorkbenchText.lineCount(original) }
    print(String(format: "Draft %d bytes | prefix check %.2f → %.2f µs | count lines %.2f → %.2f µs",
                 original.utf8.count, reference, current, previousLines, currentLines))
}

/// Measure one edit snapshot and the next unchanged AppKit update. The
/// v1.2.0 coordinator held view.string directly. Depending on the OS and
/// document, TextKit may back that String with noncontiguous UTF-16.
/// Compare only the choice of snapshot. Both paths use today's view,
/// font handling and editor update, without laying out a visible window.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkTextKitEdit() throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    for (script, line) in [("English", "Please send\nthe draft.\n\n"),
                           ("Chinese", "今天交付\n设计文稿。\n\n"),
                           ("Mixed", "👩🏽‍💻 cafe\u{301}  提案\r\n")] {
        let input = String(repeating: line, count: 768_000 / line.utf8.count)
        NativeTextPane(text: "", monospaced: false, editor: editor)
            .apply(to: scroll, coordinator: coordinator)
        view.insertText(input, replacementRange: NSRange(location: 0, length: 0))
        let selection = view.selectedRange()
        let contiguous = view.string.isContiguousUTF8
        var baseline = [UInt64](), current = [UInt64]()
        for index in 0..<12 {
            for bulk in [index.isMultiple(of: 2), !index.isMultiple(of: 2)] {
                let start = DispatchTime.now().uptimeNanoseconds
                let draft = bulk ? WorkbenchText.snapshot(view.string) : view.string
                coordinator.rendered = draft
                NativeTextPane(text: draft, monospaced: false, editor: editor)
                    .apply(to: scroll, coordinator: coordinator)
                let elapsed = DispatchTime.now().uptimeNanoseconds - start
                precondition(WorkbenchText.equal(draft, input) && view.selectedRange() == selection)
                guard index > 0 else { continue }
                if bulk { current.append(elapsed) } else { baseline.append(elapsed) }
            }
        }
        print("TextKit \(script) \(input.utf8.count) bytes, contiguous \(contiguous) | capture + refresh, median of 11 | "
              + "direct \(Double(baseline.sorted()[5]) / 1e6) ms | snapshot \(Double(current.sorted()[5]) / 1e6) ms")
    }
}

/// Time the TextKit update, including temporary highlights. The control
/// performs the same full redraw used for a batch of choices. Neither side
/// includes the initial comparison, scrolling or rendering a window.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkChoosingOneEdit() async throws {
    for (script, line) in [("English", "Please check the draft.\n"),
                           ("Chinese", "这是第十个例子，请仔细审阅。\n"),
                           ("Mixed", "↳ 👩🏽‍💻 café cafe\u{301}\r\n")] {
        let text = String(repeating: line, count: 119_000 / 64 / line.utf8.count)
        let original = String(repeating: "Starts at 15:00\n" + text, count: 64)
        let revision = String(repeating: "Starts at 16:00\n" + text, count: 64)
        let review = try await DraftReview.compare(original, revision)
        var session = DraftReviewSession(try #require(review))
        precondition(session.review.edits.count == 64)
        // The review pane defers a reveal by storing the latest range.
        // A generic, unmounted pane would accumulate attachment listeners.
        let scroll = NativeTextPane.makeScrollView(ReviewTextPane.ReviewScroll(frame: .zero))
        scroll.frame = NSRect(x: 0, y: 0, width: 440, height: 280)
        let view = try #require(scroll.documentView as? NSTextView)
        let coordinator = ReviewTextPane.Coordinator()
        func render() {
            ReviewTextPane(preview: session.preview, excluded: session.excluded, focus: session.focus,
                           reveal: session.reveal, monospaced: false).apply(to: scroll, coordinator: coordinator)
        }
        render()
        var full = [UInt64](), single = [UInt64]()
        for index in 0...11 {
            for redraw in [index.isMultiple(of: 2), !index.isMultiple(of: 2)] {
                session.toggleFocused()
                if redraw { coordinator.preview = nil }
                let start = DispatchTime.now().uptimeNanoseconds
                render()
                let duration = DispatchTime.now().uptimeNanoseconds - start
                precondition(WorkbenchText.equal(WorkbenchText.snapshot(view.string), session.preview.text))
                if index == 0 { continue }
                if redraw { full.append(duration) } else { single.append(duration) }
            }
            session.move(.next)
        }
        print("Review \(script) \(original.utf8.count) bytes, 64 edits | TextKit update, median of 11 | "
              + "full \(Double(full.sorted()[5]) / 1e6) ms | one choice \(Double(single.sorted()[5]) / 1e6) ms")
    }
}

/// Both sides evaluate identical XPath selectors on identical bytes. The old
/// workflow parsed a document for each field. The new parser lasts one reply.
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkWorkflowHTML() throws {
    let rows = String(repeating: "<p>OneclickAI offline preview</p>", count: 2_000)
    let html = "<html><body><h1>Review</h1>\(rows)<strong>Friday</strong></body></html>"
    let fields = ["//h1/text()", "//strong/text()", "//aside/text()"]
    let expected = ["Review", "Friday", ""]
    func extract(_ shared: Bool) -> [String] {
        let sample = WorkflowTextResponse(html)
        return fields.map { path in
            let response = shared ? sample : WorkflowTextResponse(html)
            return (try? response.extract(expression: path, mode: .xpath, label: "Test")) ?? ""
        }
    }
    let before = medianTime(iterations: 2, expected: expected) { extract(false) }
    let after = medianTime(iterations: 2, expected: expected) { extract(true) }
    print(String(format: "Workflow HTML %d bytes | three parses %.2f µs | one parse %.2f µs",
                 html.utf8.count, before, after))
}
