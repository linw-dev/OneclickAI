import Foundation
import NaturalLanguage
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
