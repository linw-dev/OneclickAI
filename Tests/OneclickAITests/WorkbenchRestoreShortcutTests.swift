import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

private enum RestoreTarget: CaseIterable { case input, original, revision }

@MainActor
@Test(arguments: [false, true], [false, true])
private func returningFromCompareKeepsAJustEditedSelection(caret: Bool, attached: Bool) async throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let initial = "Café\r\n🌱"
    model.replaceInput(with: initial)
    let area = NSRect(x: 0, y: 0, width: 980, height: 480)
    let host = NSHostingView(rootView: RestoreSurface(model: model).environment(\.controlActiveState, .key))
    host.frame = area
    let window = attached ? NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: true) : nil
    window?.isRestorable = false
    window?.isReleasedWhenClosed = false
    window?.contentView = host
    defer { window?.contentView = nil; window?.close() }
    host.layoutSubtreeIfNeeded()
    let field = try #require(model.inputEditor.view)
    if let window { try #require(!window.isVisible && window.makeFirstResponder(field)) }
    field.setSelectedRange(NSRange(location: initial.utf16.count, length: 0))
    field.insertText("甲", replacementRange: NSRange(location: NSNotFound, length: 0))
    if !caret { field.setSelectedRange((initial as NSString).range(of: "🌱")) }
    let saved = field.selectedRange()
    try #require(saved != NSRange())

    // Switch immediately after typing. Only yield once the mode has
    // changed, so the outgoing editor has to preserve the last edit.
    model.select(.compare)
    try await waitForAppState {
        host.layoutSubtreeIfNeeded()
        return model.inputEditor.view == nil && model.comparison.originalEditor.view != nil
    }
    model.select(.local)
    try await waitForAppState {
        host.layoutSubtreeIfNeeded()
        return model.comparison.originalEditor.view == nil && model.inputEditor.view != nil
    }
    let restored = try #require(model.inputEditor.view)
    #expect(restored !== field)
    #expect(restored.string.utf8.elementsEqual((initial + "甲").utf8))
    #expect(restored.selectedRange() == saved)
}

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
private func leavingTheCurrentPaneStopsKeysReachingThePreviousDraft(_ target: RestoreTarget) throws {
    let model = WorkbenchModel(), drafts = model.comparison
    defer { model.stop() }
    let pair = WorkbenchModel.OfflineDestination.drafts(original: "A", revision: "B")
    let input = WorkbenchModel.OfflineDestination.input("C")
    try #require(model.openOffline(target == .input ? input : pair))
    let editor: NativeTextPane.Editor
    switch target {
    case .input: editor = model.inputEditor
    case .original: editor = drafts.originalEditor
    case .revision: editor = drafts.revisionEditor
    }
    let area = NSRect(x: 0, y: 0, width: 980, height: 480)
    let window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: true)
    window.isRestorable = false
    window.isReleasedWhenClosed = false
    defer { window.contentView = nil; window.close() }
    let host = NSHostingView(rootView: RestoreSurface(model: model).environment(\.controlActiveState, .key))
    window.contentView = host
    window.setContentSize(area.size)
    host.layoutSubtreeIfNeeded()
    let field = try #require(editor.view)
    try #require(!window.isVisible && window.makeFirstResponder(field))
    try #require(window.firstResponder === field)

    // A second key can arrive before the mounted editor disappears.
    try #require(model.openOffline(target == .input ? pair : input))
    #expect(window.firstResponder !== field)
    #expect(drafts.pair.original == "A" && drafts.pair.revision == "B" && model.input == "C")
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

@MainActor
@Test(arguments: RestoreTarget.allCases)
private func incomingDraftPrecedesQueuedInputAndItsNativeUndo(_ target: RestoreTarget) async throws {
    let model = WorkbenchModel(), drafts = model.comparison
    defer { model.stop() }
    let earlier = "Café\r\n🌱 Original", incoming = "Cafe\u{301}\r\n🌱 Imported"
    let editor: NativeTextPane.Editor
    if target == .input {
        model.replaceInput(with: earlier)
        try await waitForAppState { model.hasCompletedChanges }
        editor = model.inputEditor
    } else {
        try #require(model.openOffline(.drafts(original: earlier, revision: earlier)))
        editor = target == .original ? drafts.originalEditor : drafts.revisionEditor
    }
    func draft() -> String {
        if target == .input { return model.input }
        return target == .original ? drafts.pair.original : drafts.pair.revision
    }

    let area = NSRect(x: 0, y: 0, width: 980, height: 480)
    let window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    defer { window.contentView = nil; window.close() }
    let host = NSHostingView(rootView: RestoreSurface(model: model).environment(\.controlActiveState, .key))
    window.contentView = host
    window.setContentSize(area.size)
    try await waitForAppState {
        host.layoutSubtreeIfNeeded()
        return editor.view?.window === window && editor.view?.string.utf8.elementsEqual(earlier.utf8) == true
    }
    let field = try #require(editor.view)
    try #require(!window.isVisible && window.makeFirstResponder(field))
    let history = try #require(field.undoManager)
    history.groupsByEvent = false
    switch target {
    case .original:
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("unused")
        try await drafts.openFile(file, side: .original, at: drafts.fileVersion) { _ in incoming }
        editor.focus()
    case .revision:
        try #require(model.openOffline(.drafts(original: "Another draft", revision: incoming)))
    case .input:
        let request = try #require(model.reviewResult())
        try #require(model.acceptResult(incoming, from: request))
        editor.focus()
    }

    // The first keystroke can reach this mounted editor before the next layout.
    let selection = NSRange(location: NSNotFound, length: 0)
    history.beginUndoGrouping()
    field.setMarkedText("jia", selectedRange: NSRange(location: 3, length: 0), replacementRange: selection)
    #expect(field.hasMarkedText())
    field.insertText("甲", replacementRange: selection)
    field.breakUndoCoalescing()
    history.endUndoGrouping()
    #expect(draft().utf8.elementsEqual(("甲" + incoming).utf8))
    try #require(history.canUndo)
    history.undo()
    #expect(field.string.utf8.elementsEqual(incoming.utf8))
    #expect(draft().utf8.elementsEqual(incoming.utf8))
    if target == .input {
        try #require(model.canRestore)
        model.restoreInput()
    } else {
        try #require(drafts.canUndo)
        drafts.undo()
    }
    #expect(draft().utf8.elementsEqual(earlier.utf8))
}
