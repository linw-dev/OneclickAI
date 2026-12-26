import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

private enum RestoreTarget: CaseIterable { case input, original, revision }

/// Install the actual shortcut buttons and native editors without starting
/// providers, loading app preferences or checking system permissions.
private struct RestoreSurface: View {
    @ObservedObject var model: WorkbenchModel

    var body: some View {
        if model.mode == .compare {
            DraftComparisonView(model: model.comparison, ready: model.readyForAction) { _, _ in
                Issue.record("Unexpected review")
            }
        } else {
            let workbench = WorkbenchView(model: model)
            VStack {
                if model.canRestore { workbench.inputRestoreButton }
                workbench.inputEditorPane
            }
        }
    }
}

@MainActor
@Test(arguments: RestoreTarget.allCases)
private func restoreShortcutPrecedesTheNextNativeEdit(_ target: RestoreTarget) async throws {
    let model = WorkbenchModel()
    let comparison = model.comparison
    let a = "Café", b = "Cafe\u{301}"
    let editor: NativeTextPane.Editor
    if target == .input {
        model.replaceInput(with: a)
        model.replaceInput(with: b)
        editor = model.inputEditor
    } else {
        try #require(model.openOffline(.drafts(original: a, revision: b)))
        comparison.swap()
        editor = target == .original ? comparison.originalEditor : comparison.revisionEditor
    }
    func draft() -> String {
        if target == .input { return model.input }
        return target == .original ? comparison.pair.original : comparison.pair.revision
    }

    let area = NSRect(x: 0, y: 0, width: 980, height: 480)
    let window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    defer {
        model.stop()
        window.contentView = nil
        window.close()
    }
    let host = NSHostingView(rootView: RestoreSurface(model: model).environment(\.controlActiveState, .key))
    window.contentView = host
    window.setContentSize(area.size)
    try await waitForAppState {
        host.layoutSubtreeIfNeeded()
        return editor.view?.window === window && editor.view?.string.utf8.elementsEqual(draft().utf8) == true
    }
    let view = try #require(editor.view)
    try #require(!window.isVisible && window.makeFirstResponder(view))
    let undo = try #require(view.undoManager)
    undo.groupsByEvent = false
    let key = try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [.command, .option], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: "z", charactersIgnoringModifiers: "z",
        isARepeat: false, keyCode: 6))
    try #require(key.window === window && window.performKeyEquivalent(with: key))
    try #require(window.firstResponder === view && editor.view === view)

    // No layout or main-queue turn between the shortcut and the input.
    let restored = target == .revision ? b : a
    undo.beginUndoGrouping()
    view.insertText("甲", replacementRange: NSRange(location: NSNotFound, length: 0))
    view.breakUndoCoalescing()
    undo.endUndoGrouping()
    #expect(draft().utf8.elementsEqual(("甲" + restored).utf8))
    try #require(undo.canUndo)
    undo.undo()
    #expect(draft().utf8.elementsEqual(restored.utf8))
    #expect(view.string.utf8.elementsEqual(restored.utf8))
    if target != .input {
        #expect(comparison.pair.original.utf8.elementsEqual(a.utf8))
        #expect(comparison.pair.revision.utf8.elementsEqual(b.utf8))
    }
    try #require(undo.canRedo)
    undo.redo()
    #expect(draft().utf8.elementsEqual(("甲" + restored).utf8))
}
