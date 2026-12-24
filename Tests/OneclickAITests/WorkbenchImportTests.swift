import AppKit
import OneclickCore
import Testing
@testable import OneclickAI

@MainActor
@Test func repeatedImportsKeepThePreviousDraftAndInvalidateAnOpenReview() async throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let draft = "Café\r\n原稿 👩🏽‍💻"
    let imported = "Cafe\u{301}\r\n原稿 👩🏽‍💻"
    model.edit(draft)
    model.replaceInput(with: imported)
    try await waitForAppState { model.hasCompletedChanges }
    let review = try #require(model.reviewResult())
    model.replaceInput(with: imported)
    model.receiveSelection(imported)
    #expect(!model.acceptResult("stale", from: review))
    #expect(model.input.utf8.elementsEqual(imported.utf8) && model.canRestore)
    model.restoreInput()
    #expect(model.input.utf8.elementsEqual(draft.utf8) && !model.canRestore)
    model.receiveSelection(draft)
    #expect(!model.canRestore)
}

@MainActor
@Test func repeatedSamplesAcrossToolsKeepTheLastUserDraft() {
    let model = WorkbenchModel()
    defer { model.stop() }
    model.useExample()
    #expect(!model.canRestore)
    model.edit("Unpublished note")
    model.useExample()
    model.select(TextTool.uniqueLines)
    model.useExample()
    #expect(model.showingExample && model.canRestore)
    model.receiveSelection(model.input)
    #expect(!model.showingExample && model.canRestore)
    model.restoreInput()
    #expect(model.input == "Unpublished note" && !model.showingExample)
}

@MainActor
@Test func replacingTheWholeExampleWithEqualTextPreservesUserInput() throws {
    let model = WorkbenchModel()
    let editor = model.inputEditor
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    defer {
        NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
        model.stop()
    }
    editor.view = view
    view.delegate = coordinator
    let example = model.input
    NativeTextPane(text: example, monospaced: false, editor: editor) {
        model.edit($0)
    }.apply(to: scroll, coordinator: coordinator)
    view.insertText(example, replacementRange: NSRange(location: 0, length: example.utf16.count))
    #expect(!model.showingExample && !model.canRestore)
    model.select(TextTool.uniqueLines)
    #expect(model.input.utf8.elementsEqual(example.utf8))
}
