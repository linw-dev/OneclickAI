import AppKit
import Testing
@testable import OneclickAI

@MainActor
@Test func nativeUndoAfterChangingExamplesRestoresThePriorDraftCommand() throws {
    let changes: [(WorkbenchModel) -> Void] = [
        { $0.select(.formatJSON) },
        { $0.setSteps([.cleanSpacing, .uniqueLines]) },
        { $0.select(.agent) },
        { $0.select(.onDevice) },
    ]
    for change in changes {
        let model = WorkbenchModel()
        let draft = "Unpublished · 草稿\r\nCafe\u{301} 👩🏽‍💻"
        model.edit(draft)
        model.useExample()
        let oldExample = model.input
        change(model)
        let example = model.input
        try #require(example != oldExample && model.canRestore)

        let scroll = NativeTextPane.makeScrollView()
        let view = try #require(scroll.documentView as? NSTextView)
        let coordinator = NativeTextPane.Coordinator()
        defer {
            NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
            model.stop()
        }
        coordinator.editor = model.inputEditor
        model.inputEditor.view = view
        view.delegate = coordinator
        NativeTextPane(text: example, monospaced: false, editor: model.inputEditor) {
            model.edit($0)
        }.apply(to: scroll, coordinator: coordinator)
        view.insertText("!", replacementRange: NSRange(location: example.utf16.count, length: 0))
        view.breakUndoCoalescing()
        #expect(!model.canRestore && model.input == example + "!")
        coordinator.undo.undo()
        #expect(model.canRestore && model.input == example)
        coordinator.undo.redo()
        #expect(!model.canRestore)
        coordinator.undo.undo()
        model.restoreInput()
        #expect(model.input.utf8.elementsEqual(draft.utf8) && !model.canRestore)
    }
}
