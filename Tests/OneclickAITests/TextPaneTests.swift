import AppKit
import Testing
@testable import OneclickAI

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
@Test func appKitCompositionSurvivesAnUnrelatedRefreshAndUndoIsLocal() async throws {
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
    // A deferred switch between text systems can drop the first composition.
    await withCheckedContinuation { (turn: CheckedContinuation<Void, Never>) in
        DispatchQueue.main.async { turn.resume() }
    }
    try #require(view.hasMarkedText() && view.markedRange() == NSRange(location: 0, length: 3))
    #expect(draft.isEmpty)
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
