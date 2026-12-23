import AppKit
import Testing
@testable import OneclickAI

@Test func offlineTextTools() throws {
    #expect(try LocalTextAction.joinLines.transform("这是一段\n测试。\n\nIt is a\nline break.") == "这是一段测试。\n\nIt is a line break.")
    #expect(try LocalTextAction.joinLines.transform("well-\nknown\n\n\n第二\n行") == "well-known\n\n第二行")
    #expect(try LocalTextAction.joinLines.transform("1. Plan\nreview\n2. Build\n\n- A\n- B") == "1. Plan review\n2. Build\n\n- A\n- B")
    #expect(try LocalTextAction.uniqueLines.transform("a\r\nb\r\na\r\nA") == "a\nb\nA")
    #expect(try LocalTextAction.cleanSpacing.transform("   1  2     3   \n\n   Cat\tDog ") == "1 2 3\n\nCat Dog")
    for action in LocalTextAction.allCases {
        #expect(try action.transform("") == "")
        let once = try action.transform(action.example)
        #expect(!once.isEmpty && once != action.example)
        #expect(try action.transform(once) == once)
    }
}

@Test func jsonFormatterDoesNotChangeValuesOrderOrDuplicateKeys() throws {
    let input = #"{"z":"k:, [\"x\"] \\","a":1.234567890123456789,"a":[{},[]]}"#
    let output = try LocalTextAction.formatJSON.transform(input)
    #expect(output == #"""
    {
      "z": "k:, [\"x\"] \\",
      "a": 1.234567890123456789,
      "a": [
        {},
        []
      ]
    }
    """#)
    #expect(throws: AIServiceError.self) { try LocalTextAction.formatJSON.transform("broken") }
    #expect(throws: AIServiceError.self) { try LocalTextAction.formatJSON.transform("[1,]") }
    let combining = "\"\u{0301}a,b:[text]\""
    #expect(try LocalTextAction.formatJSON.transform(combining).utf8.elementsEqual(combining.utf8))
}

@MainActor
@Test func replacingInputHasAnExplicitUndoAndDoesNotSaveHistory() {
    let model = WorkbenchModel()
    #expect(["6 行 → 3 行", "6 → 3 lines"].contains(model.changeSummary))
    model.edit("unsaved work")
    model.replaceInput(with: "")
    #expect(model.canRestore)
    model.restoreInput()
    #expect(model.input == "unsaved work")
    #expect(!model.canRestore && !model.showingExample)
    model.useExample()
    model.select(LocalTextAction.cleanSpacing)
    model.restoreInput()
    #expect(model.input == "unsaved work" && !model.showingExample)
    model.replaceInput(with: "pasted")
    model.edit("typed")
    #expect(!model.canRestore)
    model.stop()
}

@MainActor
@Test func longInputKeepsTheCompleteResultAndRespectsTheAgentLimit() async throws {
    let source = String(repeating: "提案 👋  draft\n", count: 4_000)
    let expected = String(repeating: "提案 👋 draft\n", count: 4_000)
    let model = WorkbenchModel()
    model.select(LocalTextAction.cleanSpacing)
    model.edit(source)
    #expect(model.isPreparing && model.result.isEmpty)
    let deadline = ContinuousClock.now + .seconds(4)
    while model.isPreparing && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    #expect(model.inputCount == source.count)
    #expect(model.result == expected)
    #expect(model.resultCount == expected.count)
    #expect(!model.isPreparing && model.issue == nil)

    let scroll = NativeTextPane.makeScrollView()
    scroll.frame = NSRect(x: 0, y: 0, width: 400, height: 260)
    let preview = NativeTextPane(text: model.result, monospaced: false)
    preview.apply(to: scroll)
    let text = try #require(scroll.documentView as? NSTextView)
    #expect(text.isSelectable && !text.isEditable)
    #expect(text.layoutManager?.allowsNonContiguousLayout == true)
    #expect(text.string.utf8.elementsEqual(expected.utf8))
    let selected = NSRange(location: 7, length: 5)
    text.setSelectedRange(selected)
    preview.apply(to: scroll)
    #expect(text.selectedRange() == selected)

    model.select(WorkbenchModel.Mode.agent)
    #expect(model.exceedsAgentLimit && model.issue != nil)
    let mock = MockTransport([])
    model.run(agent: AIAgent.defaults[0], service: mock.provider(), session: mock.session)
    #expect(!model.isRunning && mock.calls.isEmpty)
    model.edit("short")
    #expect(model.issue == nil && !model.exceedsAgentLimit && model.inputCount == 5)
}

@MainActor
@Test func cancelledLongPreviewCannotOverwriteLaterInput() async throws {
    let model = WorkbenchModel()
    model.select(.formatJSON)
    model.edit(String(repeating: "{", count: 25_000))
    #expect(model.isPreparing)
    model.edit("[1,2]")
    let deadline = ContinuousClock.now + .seconds(2)
    while model.result.isEmpty && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
    try await Task.sleep(for: .milliseconds(130))
    #expect(model.result == "[\n  1,\n  2\n]")
    #expect(model.resultCount == model.result.count && model.inputCount == 5)
    #expect(!model.isPreparing && model.issue == nil)
}

@MainActor
@Test func workbenchModeChangesCannotSendOrOverwriteUserInput() async throws {
    let model = WorkbenchModel()
    #expect(model.mode == .local && !model.result.isEmpty)
    model.select(LocalTextAction.formatJSON)
    #expect(model.input == LocalTextAction.formatJSON.example)
    model.edit("my text")
    model.select(LocalTextAction.joinLines)
    model.select(WorkbenchModel.Mode.agent)
    #expect(model.input == "my text")
    #expect(model.result.isEmpty)
    #expect(!model.isRunning)
    model.run(agent: AIAgent.defaults[0], service: .preset(kind: .openAI, priority: 0))
    #expect(!model.isRunning)
    model.select(WorkbenchModel.Mode.local)
    model.edit("a\nb")
    model.edit("c\nd")
    let deadline = ContinuousClock.now + .seconds(1)
    while model.result.isEmpty, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
    #expect(model.result == "c d")
    model.stop()
}
