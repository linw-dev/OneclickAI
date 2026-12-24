import Foundation
import Testing
@testable import OneclickAI

@Test func previewCountsMatchSwiftAcrossByteAndGraphemeBoundaries() throws {
    let block = String(repeating: "x", count: 16_383)
    let gap = String(repeating: "x", count: 65_535)
    let ascii = (0...127).map { String(Unicode.Scalar($0)!) }.joined()
    for text in [
        "", "\r", "\r\n", ascii, block + "\r\n" + block + "\r\n\u{b}\u{c}",
        gap + "\r\n🍵", gap + "e\u{301}\n", gap + "👩🏽‍💻\u{85}x\u{2028}y\u{2029}z",
        gap + "\u{600}ab", String(repeating: "🇳🇱👨‍👨‍👧‍👦क्ष", count: 3_000),
        "a" + String(repeating: "\u{301}", count: 40_000) + "b"
    ] {
        let counts = try WorkbenchText.previewCounts(text)
        let expected = text.reduce(into: 1) { if $1.isNewline { $0 += 1 } }
        #expect(counts.characters == text.count)
        #expect((counts.lines ?? WorkbenchText.lineCount(text)) == expected)
    }
}

@Test func cancelledPreviewCountsStopBeforeScanning() async {
    let task = Task {
        while !Task.isCancelled { await Task.yield() }
        return try WorkbenchText.previewCounts("meeting\r\nagenda")
    }
    task.cancel()
    await #expect(throws: CancellationError.self) { _ = try await task.value }
}

@MainActor
@Test func largePreviewPreservesCountsHintsAndUndoAcrossReplacements() async throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let draft = String(repeating: "A\r\nB\r\n\r\n", count: 1_024)
    model.replaceInput(with: draft)
    try await waitForAppState { !model.isPreparing }
    #expect(model.inputCount == draft.count && model.resultCount == model.result.count)
    #expect(model.changeSummary == tr("\(3073) 行 → \(2047) 行"))

    model.select(.cleanSpacing)
    let source = String(repeating: "提案  👩🏽‍💻 e\u{301}\r\n", count: 4_096)
    let output = String(repeating: "提案 👩🏽‍💻 e\u{301}\n", count: 4_096)
    model.replaceInput(with: source)
    try await waitForAppState { !model.isPreparing }
    #expect(model.result.utf8.elementsEqual(output.utf8))
    #expect(model.inputCount == source.count && model.resultCount == output.count)
    #expect(model.changeSummary == tr("精简 \(4096) 字符"))
    try #require(model.useResultAsInput())
    try await waitForAppState { !model.isPreparing }
    #expect(model.inputCount == output.count && model.resultCount == output.count)
    #expect(model.changeSummary == tr("无需调整") && model.canRestore)
    model.restoreInput()
    try await waitForAppState { !model.isPreparing }
    #expect(model.input.utf8.elementsEqual(source.utf8))
    #expect(model.result.utf8.elementsEqual(output.utf8))
    #expect(model.inputCount == source.count && model.resultCount == output.count)
}
