import AppKit
import Testing
@testable import OneclickAI

@Test func rangesUseUTF16WithoutIntegerOverflow() {
    let source = "A🦊中é\nB"
    #expect(SelectionSafety.substring(source, range: CFRange(location: 1, length: 3)) == "🦊中")
    #expect(SelectionSafety.substring(source, range: CFRange(location: 1, length: 1)) == nil)
    #expect(SelectionSafety.substring(source, range: CFRange(location: 2, length: 1)) == nil)
    #expect(SelectionSafety.substring("e\u{301}", range: CFRange(location: 1, length: 1)) == "\u{301}")
    for range in [CFRange(location: -1, length: 10), CFRange(location: 0, length: -2),
                  CFRange(location: NSNotFound, length: 1), CFRange(location: 8, length: .max)] {
        #expect(SelectionSafety.substring(source, range: range) == nil)
    }
    let selected = CFRange(location: 10, length: 2)
    #expect(SelectionSafety.sameRange(selected, selected) && SelectionSafety.sameRange(nil, nil))
    #expect(!SelectionSafety.sameRange(nil, selected) && !SelectionSafety.sameRange(selected, nil))
    #expect(!SelectionSafety.sameRange(selected, CFRange(location: 10, length: 3)))
    let caret = CFRange(location: 10, length: 0)
    #expect(!SelectionSafety.sameRange(caret, caret))
    #expect(SelectionSafety.matches(original: "好啊", range: selected, current: "好啊", currentRange: selected))
    #expect(!SelectionSafety.matches(original: "好啊", range: selected, current: "好啊", currentRange: CFRange(location: 3, length: 2)))
    #expect(!SelectionSafety.matches(original: "好啊", range: selected, current: "内容", currentRange: selected))
    #expect(!SelectionSafety.matches(original: "好啊", range: selected, current: nil, currentRange: nil))
    #expect(!SelectionSafety.matches(original: "é", range: nil, current: "e\u{0301}", currentRange: nil))
}

@Test func selectionPreservesTextStructureAndOnlySplitsIdentifiers() {
    let prepare = SelectionPreprocessor().prepare
    for source in ["func doIt() {\n    return a_b\n}", "https://one.test/a-b?q=FooBar", "a.b_c", "标题\n\n    第一段\r\n第二段", "42-7"] {
        let value = prepare(source)
        #expect(value.text == source)
        #expect(!value.wasNormalized)
    }
    #expect(prepare("getHTTPResponse_code").segments == ["get", "HTTP", "Response", "code"])
    #expect(prepare("hello--World").text == "hello World")
    #expect(prepare(" \n\t ").shouldIgnore)
    #expect(prepare("？！").shouldIgnore)
    #expect(!prepare(String(repeating: "中", count: 12_000)).shouldIgnore)
    #expect(prepare(String(repeating: "中", count: 12_001)).shouldIgnore)
    #expect(!prepare(String(repeating: "👨‍👩‍👧", count: 12_000)).shouldIgnore)
    #expect(prepare(String(repeating: "👨‍👩‍👧", count: 12_001)).shouldIgnore)
    #expect(prepare("").detectedLanguage == "und")
}

@Test func appendDoesNotOverwriteSource() {
    #expect(TextReplacementService.append("new", to: "old") == "old\nnew")
    #expect(TextReplacementService.append("new", to: "a\nb") == "a\nb\n\nnew")
    #expect(TextReplacementService.append("new", to: "a\nb\n") == "a\nb\n\nnew")
    for stop in ["\n", "\r", "\r\n", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}"] {
        let content = "a" + stop + "b"
        #expect(TextReplacementService.append("新", to: content) == content + stop + stop + "新")
        #expect(TextReplacementService.append("新", to: content + stop) == content + stop + stop + "新")
    }
    let mixed = "😺e\u{301}\r\n行\n"
    #expect(TextReplacementService.append("new", to: mixed).utf8.elementsEqual((mixed + "\r\nnew").utf8))
}

@Test func agentLimitCountsGraphemesAcrossEncodings() {
    for unit in ["s", "汉", "\r\n", "e\u{0301}", "👨‍👩‍👧", "🇳🇱", "👍🏽"] {
        let accepted = String(repeating: unit, count: SelectionPreprocessor.maximumAgentCharacters)
        #expect(!SelectionPreprocessor.exceedsAgentLimit(accepted))
        #expect(SelectionPreprocessor.exceedsAgentLimit(accepted + "尾"))
    }
}

@MainActor
@Test func pasteboardRestoresMultipleTypesAndRespectsInterveningCopies() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let manager = PasteboardManager(pasteboard: board)
    let first = NSPasteboardItem()
    first.setString("Original", forType: .string)
    first.setString("<b>Original</b>", forType: .html)
    let second = NSPasteboardItem()
    second.setString("Second item", forType: .string)
    #expect(board.writeObjects([first, second]))
    let original = try #require(manager.capture())
    let count = try #require(manager.writeTemporary("Preview", replacing: original))
    #expect(board.string(forType: .string) == "Preview")
    #expect(manager.restore(original, ifUnchangedSince: count))
    #expect(board.string(forType: .html) == "<b>Original</b>")
    #expect(board.pasteboardItems?.last?.string(forType: .string) == "Second item")
    let current = try #require(manager.capture())
    let written = try #require(manager.writeTemporary("Temporary", replacing: current))
    board.clearContents()
    board.setString("User copied this later", forType: .string)
    #expect(!manager.restore(current, ifUnchangedSince: written))
    #expect(board.string(forType: .string) == "User copied this later")
}

func sampleSelection(raw: String, full: String? = nil) -> SelectionSnapshot {
    .init(
        application: .init(displayName: "Editor", bundleIdentifier: "test.editor", processIdentifier: -1),
        rawText: raw, fullText: full, processed: SelectionPreprocessor().prepare(raw),
        focusedElement: nil, selectedRange: nil, selectionBounds: nil, insertionBounds: nil,
        capturedAt: Date(), autoSelectedMode: nil
    )
}

@MainActor
@Test func languageMetadataIsAvailableToWorkflows() throws {
    let selection = sampleSelection(raw: "The design review has moved to Friday. Please share your prototype with the team.")
    let expected = selection.processed.detectedLanguage
    #expect(expected != "und")
    for path in ["selection", "selection.processed", "selection.processed.detectedLanguage"] {
        let workflow = CustomWorkflow(name: "Language", requestBodyTemplate: #"{"data":{{ \#(path) }}}"#)
        let value = try CustomWorkflowService(workflow: workflow).renderRequestBody(selection: selection)
        let json = try #require(JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any])
        let object = json["data"] as? [String: Any]
        let processed = object?["processed"] as? [String: Any] ?? object
        let language = processed?["detectedLanguage"] as? String ?? json["data"] as? String
        #expect(language == expected)
    }
}

@MainActor
@Test func fullDocumentIsOnlyIncludedByExplicitTemplateReference() throws {
    let snapshot = sampleSelection(raw: "visible", full: #"{"hidden":"private"}"#)
    var workflow = CustomWorkflow(name: "Demo", requestBodyTemplate: #"{"input":{{selection.rawText}}}"#)
    #expect(!workflow.requiresFullText)
    let data = try CustomWorkflowService(workflow: workflow).renderRequestBody(selection: snapshot)
    #expect(data == #"{"input":"visible"}"#)
    workflow.requestBodyTemplate = #"{"input":{{selection}}}"#
    #expect(try !CustomWorkflowService(workflow: workflow).renderRequestBody(selection: snapshot).contains("private"))
    workflow.requestBodyTemplate = #"{"input":{{ selection.fullJSON.hidden }}}"#
    #expect(workflow.requiresFullText)
    #expect(try CustomWorkflowService(workflow: workflow).renderRequestBody(selection: snapshot) == #"{"input":"private"}"#)
    workflow.requestBodyTemplate = "{{selection.fullText}}"
    workflow.requestBodyMode = .rawText
    #expect(try CustomWorkflowService(workflow: workflow).renderRequestBody(selection: snapshot) == snapshot.fullText)
    workflow.requestBodyMode = .formURLEncoded
    workflow.requestBodyTemplate = "q={{selection.rawText}}"
    let encoded = try CustomWorkflowService(workflow: workflow).renderRequestBody(selection: sampleSelection(raw: "x & y=z"))
    #expect(encoded == "q=x+%26+y%3Dz")
}
