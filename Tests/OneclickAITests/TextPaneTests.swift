import AppKit
import OneclickCore
import OneclickReview
import Testing
@testable import OneclickAI

@Test func jsonPositionsUseGraphemesAndSelectTheActualComma() async throws {
    for (source, expected) in [
        ("{\r\n  \"🌱\": [\"e\u{301}\", \"中文\",\r\n  ]\r\n}", ","),
        ("{\"👩🏽‍💻\":42,   }", ","),
        ("{\"é\":3 ?}", "?"),
        ("[1,2,", ""),
        ("[1,\n  truX]", "truX"),
        ("{\"组合\u{301}\" 9}", "9"),
    ] {
        do {
            _ = try TextTool.formatJSON.apply(to: source)
            Issue.record("Expected a JSON issue")
        } catch let issue as JSONIssue {
            let selected = await issue.selection(in: source)
            let range = try #require(selected)
            #expect((source as NSString).substring(with: range) == expected)
            if expected.isEmpty { #expect(range.location == source.utf16.count) }
        }
    }
}

@MainActor
@Test func jsonLocationsClearWhenTheUserEditsOrChangesTools() async throws {
    let model = WorkbenchModel()
    model.select(TextTool.formatJSON)
    model.replaceInput(with: "[1,]")
    try await waitForAppState { model.jsonIssue != nil }
    let issue = try #require(model.jsonIssue)
    let selection = await issue.selection(in: model.input)
    #expect(selection == NSRange(location: 2, length: 1))
    model.edit("[1]")
    #expect(model.jsonIssue == nil && model.issue == nil)
    model.select(TextTool.uniqueLines)
    #expect(model.jsonIssue == nil)
}

@MainActor
@Test func nativeEditorKeepsDraftSelectionAndDoesNotChangeCodePunctuation() throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    let sample = #"{"draft":"A -- B"}"#
    var update = ""
    let input = NativeTextPane(text: sample, monospaced: true, editor: editor) { update = $0 }
    input.apply(to: scroll, coordinator: coordinator)
    #expect(view.isEditable && view.allowsUndo && !view.isRichText)
    #expect(!view.isAutomaticQuoteSubstitutionEnabled && !view.isAutomaticDashSubstitutionEnabled)
    #expect(!view.isAutomaticTextReplacementEnabled && !view.isAutomaticSpellingCorrectionEnabled)
    let range = (sample as NSString).range(of: "--")
    editor.focus(selecting: range)
    #expect(view.selectedRange() == range)
    input.apply(to: scroll, coordinator: coordinator)
    #expect(view.selectedRange() == range)
    view.insertText("🌱", replacementRange: range)
    #expect(update == #"{"draft":"A 🌱 B"}"#)
    #expect(coordinator.rendered == view.string)
    NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
    #expect(coordinator.rendered == nil && coordinator.onEdit == nil)
}

@MainActor
@Test func appendingStreamTextPreservesReadingSelectionAcrossGraphemeBoundaries() throws {
    let scroll = NativeTextPane.makeScrollView()
    let coordinator = NativeTextPane.Coordinator()
    let view = try #require(scroll.documentView as? NSTextView)
    var text = String(repeating: "Sample 🌱\n", count: 3_000) + "e"
    NativeTextPane(text: text, monospaced: false).apply(to: scroll, coordinator: coordinator)
    let selection = NSRange(location: 10, length: 6)
    view.setSelectedRange(selection)
    for suffix in ["\u{301}", " 你好", "👩", "🏽", "\u{200d}💻", "\r", "\n"] {
        text += suffix
        NativeTextPane(text: text, monospaced: false).apply(to: scroll, coordinator: coordinator)
        #expect(view.string.utf8.elementsEqual(text.utf8))
        #expect(view.selectedRange() == selection)
    }
    NativeTextPane(text: "unrelated", monospaced: false).apply(to: scroll, coordinator: coordinator)
    #expect(view.string == "unrelated" && view.selectedRange() == NSRange(location: 0, length: 0))
}

@MainActor
@Test func appKitCompositionSurvivesAnUnrelatedRefreshAndUndoIsLocal() throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    var draft = ""
    let pane = NativeTextPane(text: draft, monospaced: false, editor: editor) { draft = $0 }
    pane.apply(to: scroll, coordinator: coordinator)
    let marked = "pin"
    view.setMarkedText(marked, selectedRange: NSRange(location: 3, length: 0),
                       replacementRange: NSRange(location: 0, length: 0))
    #expect(view.hasMarkedText())
    pane.apply(to: scroll, coordinator: coordinator)
    #expect(view.hasMarkedText() && view.string == marked)
    view.insertText("拼", replacementRange: view.markedRange())
    #expect(!view.hasMarkedText() && draft == "拼")
    view.insertText("音", replacementRange: NSRange(location: 1, length: 0))
    view.breakUndoCoalescing()
    #expect(draft == "拼音" && coordinator.undo.canUndo)
    NativeTextPane(text: "changed", monospaced: false, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    #expect(view.string == "changed" && !coordinator.undo.canUndo)
}

@MainActor
@Test func longProviderOutputCountsCompleteCharactersOnceAtTheEnd() async throws {
    let body = String(repeating: "e\u{301} 👩🏽‍💻\n", count: 1_500)
    let transport = MockTransport([.init(200, try sse(body) + "\n\ndata: [DONE]\n", chunkSize: 4096)])
    let model = WorkbenchModel()
    model.select(WorkbenchModel.Mode.agent)
    model.run(agent: AIAgent.defaults[0], service: transport.provider(), session: transport.session)
    try await waitForAppState { !model.isRunning }
    #expect(model.issue == nil && !model.isRunning)
    #expect(model.result.utf8.elementsEqual(body.utf8))
    #expect(model.resultCount == body.count)
}

@Test func jsonSelectionIncludesTheClusterContainingACombiningError() async throws {
    let source = "\"🌱\"\u{301}X"
    do {
        _ = try TextTool.formatJSON.apply(to: source)
        Issue.record("Expected invalid JSON")
    } catch let issue as JSONIssue {
        let selected = await issue.selection(in: source)
        let range = try #require(selected)
        let expected = "\"\u{301}"
        #expect((source as NSString).substring(with: range) == expected)
        #expect(issue.utf16Offset == 4 && issue.utf8Offset == 6)
    }
}

@MainActor
@Test func removeTrailingJSONCommaIsExactUndoableAndChecksTheLiveEditor() async throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    let source = "{\r\n  \"🌱\": [1, \"e\u{301},2\",  \r\n]\n}"
    let expected = "{\r\n  \"🌱\": [1, \"e\u{301},2\"  \r\n]\n}"
    var stored = source
    NativeTextPane(text: source, monospaced: true, editor: editor) { stored = $0 }
        .apply(to: scroll, coordinator: coordinator)
    do {
        _ = try TextTool.formatJSON.apply(to: source)
        Issue.record("Expected a trailing comma")
    } catch let issue as JSONIssue {
        #expect(issue.reason == .trailingComma)
        let selection = await issue.selection(in: source)
        let range = try #require(selection)
        #expect(!editor.removeComma(at: NSRange(location: 0, length: 1), in: source))
        #expect(!editor.removeComma(at: range, in: source + "changed"))
        #expect(view.string.utf8.elementsEqual(source.utf8))
        #expect(editor.removeComma(at: range, in: source))
        #expect(view.string.utf8.elementsEqual(expected.utf8))
        #expect(stored.utf8.elementsEqual(expected.utf8))
        _ = try TextTool.formatJSON.apply(to: stored)
        #expect(coordinator.undo.canUndo)
        coordinator.undo.undo()
        #expect(view.string.utf8.elementsEqual(source.utf8))
        #expect(stored.utf8.elementsEqual(source.utf8))
        coordinator.undo.redo()
        #expect(view.string.utf8.elementsEqual(expected.utf8))
    }
    NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
}

@MainActor
@Test func nativeEditorSharesAnExactSnapshotUntilTheNextEdit() throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    coordinator.editor = editor
    editor.view = view
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    var draft = ""
    NativeTextPane(text: draft, monospaced: false, editor: editor) { draft = $0 }
        .apply(to: scroll, coordinator: coordinator)
    let input = "\u{feff}" + String(repeating: "e\u{301}\0👩🏽‍💻 文\r\né หัวข้อ\n", count: 5_000)
    view.insertText(input, replacementRange: NSRange(location: 0, length: 0))
    let prior = draft
    #expect(prior.isContiguousUTF8 && coordinator.rendered?.isContiguousUTF8 == true)
    #expect(prior.utf8.elementsEqual(input.utf8))
    view.breakUndoCoalescing()
    view.insertText("🌱", replacementRange: NSRange(location: 1, length: 2))
    #expect(prior.utf8.elementsEqual(input.utf8))
    let expected = (input as NSString).replacingCharacters(in: NSRange(location: 1, length: 2), with: "🌱")
    #expect(draft.isContiguousUTF8 && draft.utf8.elementsEqual(expected.utf8))
    let selection = view.selectedRange()
    NativeTextPane(text: draft, monospaced: false, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    #expect(view.selectedRange() == selection && coordinator.undo.canUndo)
}

@MainActor
@Test func undoOfOneCharacterInALongDocumentKeepsPreviewAndEditorInSync() async throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let text = "A🙂\n" + String(repeating: "Please send\nthe draft.\n\n", count: 1_000)
    model.replaceInput(with: text)
    let scroll = NativeTextPane.makeScrollView()
    let coordinator = NativeTextPane.Coordinator()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    model.inputEditor.view = view
    coordinator.editor = model.inputEditor
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    NativeTextPane(text: text, monospaced: false, editor: model.inputEditor, onEdit: model.edit)
        .apply(to: scroll, coordinator: coordinator)
    let change = NSRange(location: 1, length: 2)
    view.setSelectedRange(change)
    view.insertText("界", replacementRange: change)
    view.breakUndoCoalescing()
    let revised = model.input
    #expect(revised.hasPrefix("A界\n") && coordinator.undo.canUndo)
    coordinator.undo.undo()
    #expect(view.string.utf8.elementsEqual(text.utf8) && model.input.utf8.elementsEqual(text.utf8))
    try await waitForAppState { !model.isPreparing }
    #expect(try model.result == TextTool.joinLines.apply(to: text))
    coordinator.undo.redo()
    #expect(view.string.utf8.elementsEqual(revised.utf8) && model.input.utf8.elementsEqual(revised.utf8))
    try await waitForAppState { !model.isPreparing }
    #expect(try model.result == TextTool.joinLines.apply(to: revised))
}

@MainActor
@Test func largeWholeDocumentReplacementsBudgetOnlyTheirOwnRunOfEdits() throws {
    let scroll = NativeTextPane.makeScrollView()
    let coordinator = NativeTextPane.Coordinator()
    let editor = NativeTextPane.Editor()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    coordinator.editor = editor
    let undo = coordinator.undo
    undo.groupsByEvent = false
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    let line = String(repeating: "x", count: 63) + "\n"
    let document = String(repeating: line, count: 32_768)
    func replace(with text: String, in range: NSRange? = nil) {
        let target = range ?? NSRange(location: 0, length: view.textStorage?.length ?? 0)
        view.setSelectedRange(target)
        view.breakUndoCoalescing()
        undo.beginUndoGrouping()
        view.insertText(text, replacementRange: target)
        view.breakUndoCoalescing()
        undo.endUndoGrouping()
    }
    NativeTextPane(text: "0" + document, monospaced: false, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    for i in 1...10 {
        replace(with: "\(i)" + document)
        #expect(undo.levelsOfUndo == (i <= 8 ? 0 : 8))
    }
    for i in (2...9).reversed() {
        try #require(undo.canUndo)
        undo.undo()
        #expect(coordinator.rendered?.hasPrefix("\(i)x") == true)
    }
    #expect(!undo.canUndo)
    for _ in 0..<8 { undo.redo() }
    #expect(coordinator.rendered?.hasPrefix("10x") == true && !undo.canRedo)
    let small = String(repeating: line, count: 2_048)
    for _ in 0..<4 { replace(with: small) }
    #expect(undo.levelsOfUndo > 8)
    for _ in 0..<12 { replace(with: "a", in: NSRange(location: 0, length: 0)) }
    #expect(undo.levelsOfUndo == 0)
    for _ in 0..<12 { undo.undo() }
    #expect(coordinator.rendered == small && undo.canUndo)
    NativeTextPane(text: "Other", monospaced: false, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    #expect(!undo.canUndo && !undo.canRedo && undo.levelsOfUndo == 0)
}

@MainActor
@Test func reviewReplacesOneChoiceWithoutDroppingTheReadersSelection() async throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let manager = try #require(view.layoutManager)
    let coordinator = ReviewTextPane.Coordinator()
    let anchor = "👩🏽‍💻 document"
    let text = "Old \(anchor)\nA new note.\nSee you at 15:30."
    let revision = "Revised \(anchor)\nA note. 🙂\nSee you at 16:00."
    let review = try await DraftReview.compare(text, revision)
    var session = DraftReviewSession(try #require(review))
    func update() {
        ReviewTextPane(preview: session.preview, excluded: session.excluded, focus: session.focus,
                       reveal: session.reveal, monospaced: false).apply(to: scroll, coordinator: coordinator)
        #expect(view.string.utf8.elementsEqual(session.preview.text.utf8))
        for (i, range) in session.preview.ranges.enumerated() where range.length > 0 {
            let mark = manager.temporaryAttribute(.backgroundColor, atCharacterIndex: range.location,
                                                  effectiveRange: nil)
            #expect((mark == nil) == session.excluded.contains(i))
        }
    }
    update()
    view.setSelectedRange((revision as NSString).range(of: anchor))
    for i in session.review.edits.indices {
        session.choose(false, at: i)
        update()
        #expect(view.selectedRange() == (session.preview.text as NSString).range(of: anchor))
    }
    #expect(view.string == text)
    session.undo()
    update()
    session.redo()
    update()
    session.chooseAll(true)
    update()
    // A new session can have the same number of choices. Verify both
    // unchanged regions before reusing the previous document's layout.
    let other = try await DraftReview.compare("Old café today", "New café today")
    session = DraftReviewSession(try #require(other))
    session.toggleFocused()
    update()
    #expect(view.string == "Old café today")
}
