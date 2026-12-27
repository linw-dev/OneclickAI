import AppKit
import OneclickCore
import Testing
@testable import OneclickAI

/// Observe the cost directly. Timing depends on the machine and font caches.
private final class OutgoingDraftEdits: NSObject, NSTextStorageDelegate {
    private(set) var restyled = false
    private var replaced = false

    func textStorage(
        _ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions,
        range: NSRange, changeInLength: Int
    ) {
        if mask.contains(.editedCharacters) { replaced = true }
        if !replaced, mask.contains(.editedAttributes), range.length == storage.length {
            restyled = true
        }
    }
}

@MainActor
private final class ReplacementPane {
    let scroll = NativeTextPane.makeScrollView()
    let coordinator = NativeTextPane.Coordinator()
    let view: NSTextView
    let storage: NSTextStorage
    let window: NSWindow

    init(editor: NativeTextPane.Editor) throws {
        let area = NSRect(x: 0, y: 0, width: 491, height: 280)
        window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        try #require(!window.canBecomeKey && !window.canBecomeMain && !window.isVisible)
        window.contentView = scroll
        window.setContentSize(area.size)
        view = try #require(scroll.documentView as? NSTextView)
        storage = try #require(view.textStorage)
        view.delegate = coordinator
        editor.view = view
        coordinator.editor = editor
        coordinator.undo.groupsByEvent = false
    }

    func apply(_ pane: NativeTextPane) {
        pane.apply(to: scroll, coordinator: coordinator)
        scroll.layoutSubtreeIfNeeded()
    }

    func close() {
        NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
        window.contentView = nil
        window.close()
    }
}

private let outgoingDraft = String(repeating: "计划 review 👋 ", count: 1_200)
    + "marker " + String(repeating: "计划 review 👋 ", count: 1_200)

@MainActor
@Test func nativeDraftReplacementImportsIntoTheSelectedJSONTool() throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    model.select(TextTool.formatJSON)
    model.replaceInput(with: outgoingDraft)
    model.select(.agent)
    let workbench = WorkbenchView(model: model)
    let pane = try ReplacementPane(editor: model.inputEditor)
    defer { pane.close() }
    pane.apply(workbench.inputEditorPane)
    let target = (outgoingDraft as NSString).range(of: "marker")
    model.inputEditor.focus(selecting: target)
    #expect(pane.view.selectedRange() == target)
    #expect(!workbench.inputEditorPane.monospaced)

    let incoming = #"{"item":"完成 ✅"}"#
    try #require(model.openOffline(.input(incoming)))
    #expect(model.mode == .local && workbench.inputEditorPane.monospaced)
    let edits = OutgoingDraftEdits()
    let original = pane.storage.delegate
    pane.storage.delegate = edits
    pane.apply(workbench.inputEditorPane)
    pane.storage.delegate = original
    #expect(!edits.restyled)
    #expect(pane.view.string == incoming && pane.view.selectedRange() == NSRange())
    #expect(pane.view.visibleRect.minY == 0)
    let mono = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
    #expect(pane.view.typingAttributes[.font] as? NSFont == mono)
    #expect(pane.storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == mono)
    #expect(!pane.coordinator.undo.canUndo && model.canRestore)

    let undo = pane.coordinator.undo
    undo.beginUndoGrouping()
    pane.view.insertText("x", replacementRange: NSRange())
    pane.view.breakUndoCoalescing()
    undo.endUndoGrouping()
    #expect(pane.storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == mono)
    #expect(model.input == "x" + incoming)
    try #require(undo.canUndo)
    undo.undo()
    #expect(model.input == incoming && model.canRestore)
    model.restoreInput()
    pane.apply(workbench.inputEditorPane)
    #expect(pane.view.string.utf8.elementsEqual(outgoingDraft.utf8))
    #expect(!undo.canUndo && !undo.canRedo && !model.canRestore)
    #expect(!pane.window.isVisible)
}

@MainActor
@Test func nativeDraftReplacementPreservesCompositionAndResetsEmptyTypingFont() throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    model.select(TextTool.formatJSON)
    model.replaceInput(with: outgoingDraft)
    let editor = model.inputEditor
    let pane = try ReplacementPane(editor: editor)
    defer { pane.close() }
    let workbench = WorkbenchView(model: model)
    pane.apply(workbench.inputEditorPane)
    let range = (outgoingDraft as NSString).range(of: "marker")
    editor.focus(selecting: range)
    let undo = pane.coordinator.undo
    undo.beginUndoGrouping()
    pane.view.setMarkedText("pin", selectedRange: NSRange(location: 3, length: 0), replacementRange: range)
    let marked = pane.view.markedRange()
    try #require(pane.view.hasMarkedText())
    #expect(!model.openOffline(.input("blocked")))
    let markedStyle = pane.view.typingAttributes[.paragraphStyle] as? NSParagraphStyle
    pane.apply(NativeTextPane(text: model.input, monospaced: false, editor: editor) { model.edit($0) })
    #expect(pane.view.hasMarkedText() && pane.view.markedRange() == marked)
    #expect((pane.view.typingAttributes[.paragraphStyle] as? NSParagraphStyle) == markedStyle)
    #expect(model.input == outgoingDraft)
    pane.view.insertText("拼", replacementRange: marked)
    pane.view.breakUndoCoalescing()
    undo.endUndoGrouping()
    #expect(!pane.view.hasMarkedText() && model.input.contains("拼"))

    pane.apply(NativeTextPane(text: "", monospaced: false, editor: editor))
    let font = NSFont.systemFont(ofSize: 15)
    #expect(pane.view.string.isEmpty && pane.view.selectedRange() == NSRange())
    #expect(pane.view.typingAttributes[.font] as? NSFont == font)
    #expect(!undo.canUndo)
    undo.beginUndoGrouping()
    pane.view.insertText("text", replacementRange: NSRange())
    undo.endUndoGrouping()
    #expect(pane.storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == font)
}

@MainActor
@Test(arguments: [0, 2])
func nativeDraftReplacementKeepsFirstParagraphSpacing(selectionLength: Int) throws {
    let editor = NativeTextPane.Editor()
    let pane = try ReplacementPane(editor: editor)
    defer { pane.close() }
    let spacing = try #require(pane.view.defaultParagraphStyle?.lineSpacing)
    let undo = pane.coordinator.undo

    func check(_ text: String) throws {
        try #require(pane.view.string.utf8.elementsEqual(text.utf8))
        let style = try #require(pane.storage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        #expect(style.lineSpacing == spacing)
    }
    func typeAtSelection() {
        undo.beginUndoGrouping()
        pane.view.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        pane.view.breakUndoCoalescing()
        undo.endUndoGrouping()
    }

    pane.apply(NativeTextPane(text: "", monospaced: false, editor: editor))
    typeAtSelection()
    try check("x")

    let draft = "Alpha\nSecond line"
    let input = NativeTextPane(text: draft, monospaced: true, editor: editor)
    pane.apply(input)
    try check(draft)
    let selection = NSRange(location: 0, length: selectionLength)
    editor.focus(selecting: selection)
    pane.apply(input)
    #expect(pane.view.selectedRange() == selection)
    typeAtSelection()
    let edited = (draft as NSString).replacingCharacters(in: selection, with: "x")
    try check(edited)
    try #require(undo.canUndo)
    undo.undo()
    try check(draft)
    #expect(pane.view.selectedRange() == selection)
    try #require(undo.canRedo)
    undo.redo()
    try check(edited)
}

@MainActor
@Test func nativeDraftReplacementRemountsWithTheNewSelectionAndFont() throws {
    let editor = NativeTextPane.Editor()
    let incoming = "👩🏾‍🚀 北京 next line"
    let selection = (incoming as NSString).range(of: "next")
    let pane = try ReplacementPane(editor: editor)
    pane.apply(NativeTextPane(text: outgoingDraft, monospaced: false, editor: editor))
    editor.focus(selecting: (outgoingDraft as NSString).range(of: "marker"))
    pane.apply(NativeTextPane(text: incoming, monospaced: true, editor: editor))
    #expect(pane.view.selectedRange() == NSRange())
    editor.focus(selecting: selection)
    pane.close()
    #expect(editor.view == nil && pane.coordinator.rendered == nil && pane.view.delegate == nil)

    let mounted = try ReplacementPane(editor: editor)
    defer { mounted.close() }
    mounted.apply(NativeTextPane(text: incoming, monospaced: true, editor: editor))
    #expect(mounted.view.selectedRange() == selection)
    let mono = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
    #expect(mounted.storage.attribute(.font, at: selection.location, effectiveRange: nil) as? NSFont == mono)
    #expect(!mounted.coordinator.undo.canUndo)
}
