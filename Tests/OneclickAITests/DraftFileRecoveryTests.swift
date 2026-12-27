import AppKit
import Testing
@testable import OneclickAI

private enum RepeatedDraftEdit: CaseIterable {
    case selection, entireDraft, originalImport, revisionImport, beforeRead
}

@MainActor
@Test(arguments: RepeatedDraftEdit.allCases)
private func repeatedEditRejectsAnOlderFileWithoutLosingNativeUndo(_ edit: RepeatedDraftEdit) async throws {
    let drafts = DraftComparison()
    let earlier = "Older draft 🌱"
    let current = "Cafe\u{301}"
    drafts.prepare(original: earlier, revision: "Other draft")
    let editor = drafts.originalEditor
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let coordinator = NativeTextPane.Coordinator()
    coordinator.editor = editor
    view.delegate = coordinator
    editor.view = view
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    let undo = coordinator.undo
    undo.groupsByEvent = false
    func render() {
        NativeTextPane(text: drafts.pair.original, monospaced: false, editor: editor) {
            drafts.edit($0, side: .original, replacingAll: editor.replacingAll)
        }.apply(to: scroll, coordinator: coordinator)
    }
    func replace(_ text: String, length: Int) {
        undo.beginUndoGrouping()
        view.insertText(text, replacementRange: NSRange(location: 0, length: length))
        view.breakUndoCoalescing()
        undo.endUndoGrouping()
    }

    render()
    replace(current, length: earlier.utf16.count)
    try #require(drafts.pair.original.utf8.elementsEqual(current.utf8) && undo.canUndo)
    let version = drafts.version, picked = drafts.fileVersion
    if edit == .beforeRead {
        // The picker has captured the version but its read task has not started yet.
        try #require(drafts.readingFile == nil)
        replace("C", length: 1)
    }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("unused")
    await #expect(throws: DraftFile.Failure.changed) {
        try await drafts.openFile(url, side: .original, at: picked) { _ in
            switch edit {
            case .beforeRead: Issue.record("A stale picker must not start a read")
            case .selection: replace("C", length: 1)
            case .entireDraft: replace(current, length: current.utf16.count)
            case .originalImport: try drafts.importText(current, side: .original, at: version)
            case .revisionImport: try drafts.importText("Other draft", side: .revision, at: version)
            }
            return "Earlier file selection"
        }
    }
    render()
    #expect(drafts.readingFile == nil && !drafts.canUndo)
    #expect(drafts.pair.original.utf8.elementsEqual(current.utf8))
    #expect(drafts.pair.revision == "Other draft")
    // TextKit can register a separate native undo group for an equal replacement.
    for _ in 0..<2 where undo.canUndo && drafts.pair.original != earlier { undo.undo() }
    #expect(view.string == earlier && drafts.pair.original == earlier)
}
