import Combine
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

@Test func streamedCountsFollowAppendsRevisionsAndByteLimits() {
    var counter = WorkbenchText.StreamCount()
    var previous = ""
    func deliver(_ text: String) {
        let observed = counter.update(text, after: previous)
        let expected = text.utf8.count <= 8_192 ? text.count : nil
        #expect(observed == expected)
        previous = text
    }

    for sentence in ["小鹿，慢点。\r\n下一句", "e\u{301}🇳🇱🇵🇹", "👩🏽‍💻👨‍👨‍👧‍👦", "क्षत्रिय한글"] {
        var body = "前文："
        for scalar in sentence.unicodeScalars {
            body.unicodeScalars.append(scalar)
            deliver(body)
        }
    }
    let edge = String(repeating: "甲", count: 2_730) + "AB"
    for text in ["", "é音", "e\u{301}音", "e\u{301}音符", "另起一句", "另起一句", edge, edge + "!",
                 edge + "!!", edge, "短", "短句", ""] {
        deliver(text)
    }
}

@MainActor
private final class CountPreviewSource: DeviceTextModel {
    weak var model: WorkbenchModel?
    private var published = [Int?]()
    let longText = String(repeating: "窗边🍵\r\n", count: 1_024)

    func status() async -> DeviceModelStatus { .available }

    func generate(text: String, agent: AIAgent,
                  onPreview: @escaping @MainActor @Sendable (String) -> Void) async throws -> String {
        let model = try #require(model)
        let changes = model.$resultCount.dropFirst().sink { [weak self] count in self?.published.append(count) }
        defer { changes.cancel() }
        for part in ["甲", "甲乙", "甲乙\r", "甲乙\r\n", "改稿", longText, longText + "续"] {
            onPreview(part)
            #expect(model.result.utf8.elementsEqual(part.utf8))
            #expect(model.resultCount == (part.utf8.count <= 8_192 ? part.count : nil))
            #expect(!model.hasCompletedResult && model.resultForCopy() == nil)
        }
        #expect(published == [1, 2, 3, 2, nil])
        return longText + "终稿"
    }
}

@MainActor
@Test func streamedResultsStillPublishEveryTextAndTheFinalCharacterCount() async throws {
    let source = CountPreviewSource()
    let model = WorkbenchModel(deviceModel: source)
    source.model = model
    defer { model.stop() }
    model.select(.onDevice)
    await model.checkDeviceModel()
    model.edit("输入稿。")
    model.runOnDevice(agent: AIAgent.defaults[0])
    try await waitForAppState { !model.isRunning }
    let final = source.longText + "终稿"
    #expect(model.resultForCopy()?.utf8.elementsEqual(final.utf8) == true)
    #expect(model.resultCount == final.count)
    #expect(model.input == "输入稿。")
}
