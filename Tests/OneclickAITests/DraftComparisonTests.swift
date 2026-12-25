import AppKit
import OneclickReview
import Testing
@testable import OneclickAI

@MainActor
@Test func comparingTwoDraftsIsIndependentOfModelRouting() async throws {
    let workbench = WorkbenchModel()
    let mock = MockTransport([])
    workbench.select(.compare)
    let drafts = workbench.comparison
    #expect(drafts.pair.isSample && drafts.pair.status == .ready)
    drafts.edit("Confidential original", side: .original)
    drafts.edit("Private revision", side: .revision)
    workbench.run(agent: AIAgent.defaults[0], service: mock.provider(), session: mock.session)
    workbench.runOnDevice(agent: AIAgent.defaults[0])
    #expect(!workbench.isRunning && mock.calls.isEmpty)
    workbench.select(.agent)
    #expect(workbench.showingExample && workbench.input != drafts.pair.revision)
    #expect(workbench.input != drafts.pair.original && workbench.result.isEmpty)
    workbench.select(.compare)
    #expect(drafts.pair.original == "Confidential original")
    #expect(drafts.pair.revision == "Private revision")
    #expect(!workbench.isRunning && mock.calls.isEmpty)
}

@MainActor
@Test func firstComparisonUsesOnlyCompletedResultsAndNeverOverwritesLaterDrafts() async throws {
    let workbench = WorkbenchModel()
    workbench.edit("note\nline")
    try await waitForAppState { workbench.result == "note line" }
    workbench.select(.compare)
    let drafts = workbench.comparison
    #expect(drafts.pair.original == "note\nline" && drafts.pair.revision == "note line")
    #expect(!drafts.pair.isSample)
    drafts.edit("revision", side: .revision)
    workbench.select(.local)
    workbench.edit("something\nelse")
    try await waitForAppState { workbench.result == "something else" }
    workbench.select(.compare)
    #expect(drafts.pair.original == "note\nline" && drafts.pair.revision == "revision")
    let snapshot = drafts.version
    workbench.acceptReview("edited", from: snapshot)
    #expect(workbench.mode == .local && workbench.input == "edited")
    workbench.restoreInput()
    #expect(workbench.input == "something\nelse")
    workbench.stop()
}

@MainActor
@Test func comparisonCannotApplyAfterNewInputArrives() async throws {
    let workbench = WorkbenchModel()
    workbench.select(.compare)
    let snapshot = workbench.comparison.version
    workbench.comparison.edit("new draft", side: .original)
    workbench.acceptReview("outdated", from: snapshot)
    #expect(workbench.mode == .compare)
    let next = workbench.comparison.version
    workbench.receiveSelection("From Services")
    workbench.acceptReview("outdated", from: next)
    #expect(workbench.input == "From Services" && workbench.mode == .local)
    workbench.stop()
}

@MainActor
@Test func comparisonCommandUndoRestoresBothSidesWithoutMixingInSamples() throws {
    let comparison = DraftComparison()
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    #expect(!comparison.paste(from: clipboard, side: .revision))
    #expect(comparison.pair.isSample && !comparison.canUndo)
    #expect(clipboard.setString("revision\r\n💡", forType: .string))
    let stamp = clipboard.changeCount
    #expect(comparison.paste(from: clipboard, side: .revision))
    #expect(comparison.pair.original.isEmpty && !comparison.pair.isSample)
    #expect(comparison.pair.revision == "revision\r\n💡" && clipboard.changeCount == stamp)
    #expect(comparison.pair.status == .missing)
    comparison.edit("input", side: .original)
    #expect(!comparison.canUndo && comparison.pair.status == .ready)
    comparison.swap()
    #expect(comparison.pair.revision == "input" && comparison.pair.original == "revision\r\n💡")
    comparison.undo()
    #expect(comparison.pair.original == "input" && !comparison.canUndo)
    comparison.loadSample()
    #expect(comparison.pair.isSample)
    comparison.undo()
    #expect(comparison.pair.original == "input" && comparison.pair.revision == "revision\r\n💡")
    comparison.clear()
    #expect(comparison.pair.status == .missing && comparison.pair.revision.isEmpty)
    comparison.undo()
    #expect(comparison.pair.revision == "revision\r\n💡")
}

@MainActor
@Test func comparisonUsesExactByteLimitsAndSpelling() {
    let model = DraftComparison()
    model.edit("e\u{301}", side: .original)
    model.edit("é", side: .revision)
    #expect(model.pair.status == .ready)
    model.edit("é", side: .original)
    #expect(model.pair.status == .identical)
    let maximum = String(repeating: "🌿", count: DraftReview.byteLimit / 4)
    model.edit(maximum, side: .original)
    #expect(model.pair.status == .ready)
    model.edit(maximum + "x", side: .revision)
    #expect(model.pair.status == .oversized)
    #expect(model.pair.revision.utf8.count == DraftReview.byteLimit + 1)
}

@MainActor
@Test func comparingHistoryPreservesTheOpenPairAndOriginalWorkbenchText() {
    let workbench = WorkbenchModel()
    workbench.edit("current input")
    workbench.select(.compare)
    workbench.comparison.edit("pending", side: .revision)
    workbench.select(.agent)
    workbench.openOffline(.drafts(original: "before", revision: "after"))
    #expect(workbench.mode == .compare && !workbench.isRunning)
    #expect(workbench.comparison.pair.original == "before")
    #expect(workbench.comparison.pair.revision == "after")
    workbench.comparison.undo()
    #expect(workbench.comparison.pair.original == "current input")
    #expect(workbench.comparison.pair.revision == "pending")
    #expect(workbench.input == "current input")
    workbench.stop()
}

@MainActor
@Test func resultReviewCannotReplaceASelectionWithTheSameOutput() async throws {
    let workbench = WorkbenchModel()
    workbench.select(.cleanSpacing)
    workbench.edit("a  b")
    try await waitForAppState { workbench.result == "a b" }
    let request = try #require(workbench.reviewResult())
    workbench.receiveSelection("  a b  ")
    try await waitForAppState { workbench.result == "a b" }
    workbench.acceptResult("old review", from: request)
    #expect(workbench.input == "  a b  ")
    let current = try #require(workbench.reviewResult())
    workbench.acceptResult(current.result, from: current)
    #expect(workbench.input == "a b")
    workbench.restoreInput()
    #expect(workbench.input == "  a b  ")
    workbench.stop()
}

@MainActor
@Test func nativeReplacementStartsAFreshComparisonAndPartialEditsKeepSampleLabels() throws {
    let comparison = DraftComparison()
    let original = comparison.pair.original
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    NativeTextPane(text: original, monospaced: false, editor: editor) {
        comparison.edit($0, side: .original, replacingAll: editor.replacingAll)
    }.apply(to: scroll, coordinator: coordinator)
    view.setSelectedRange(NSRange(location: 0, length: original.utf16.count))
    view.insertText("First real draft", replacementRange: view.selectedRange())
    #expect(comparison.pair.original == "First real draft")
    #expect(comparison.pair.revision.isEmpty && comparison.pair.status == .missing)
    #expect(comparison.pair.samples.isEmpty && !editor.replacingAll)
    NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
    comparison.loadSample()
    comparison.edit(original + "!", side: .original)
    #expect(comparison.pair.samples == [.revision])
    comparison.swap()
    #expect(comparison.pair.samples == [.original])
    comparison.edit("Replaced", side: .original, replacingAll: true)
    #expect(comparison.pair.samples.isEmpty && comparison.pair.revision == original + "!")
}

@MainActor
@Test func leavingAndReenteringCompareInvalidatesOldReviewActions() {
    let workbench = WorkbenchModel()
    workbench.select(.compare)
    let snapshot = workbench.comparison.version
    workbench.receiveSelection("New selection")
    workbench.select(.compare)
    workbench.acceptReview("Delayed action", from: snapshot)
    #expect(workbench.mode == .compare && workbench.input == "New selection")
    #expect(workbench.comparison.version != snapshot)
    workbench.stop()
}

@MainActor
@Test func uncommittedTextProtectsBothEditorsAndPreventsSendingOldInput() throws {
    for mode in [WorkbenchModel.Mode.agent, .compare] {
        let model = WorkbenchModel()
        model.edit("Committed")
        model.select(mode)
        let editor = mode == .agent ? model.inputEditor : model.comparison.originalEditor
        let scroll = NativeTextPane.makeScrollView()
        let view = try #require(scroll.documentView as? NSTextView)
        let coordinator = NativeTextPane.Coordinator()
        coordinator.editor = editor
        view.delegate = coordinator
        editor.view = view
        NativeTextPane(text: "Committed", monospaced: false, editor: editor)
            .apply(to: scroll, coordinator: coordinator)
        let end = NSRange(location: view.string.utf16.count, length: 0)
        view.setMarkedText("pin", selectedRange: NSRange(location: 3, length: 0), replacementRange: end)
        #expect(!SettingsWindowController.canNavigate(hasSheet: false, leaving: model))
        #expect(!model.readyForAction() && model.waitingForComposition)
        model.select(.local)
        model.receiveSelection("Unrelated")
        #expect(!model.openOffline(.drafts(original: "old", revision: "new")))
        #expect(!model.openOffline(.compare))
        #expect(!model.openOffline(.tool(.cleanSpacing)))
        let mock = MockTransport([])
        model.run(agent: AIAgent.defaults[0], service: mock.provider(), session: mock.session)
        #expect(!model.isRunning && mock.calls.isEmpty)
        #expect(model.mode == mode && model.input == "Committed")
        #expect(view.string == "Committedpin" && view.hasMarkedText())
        view.insertText("拼", replacementRange: view.markedRange())
        #expect(model.readyForAction() && !model.waitingForComposition)
        #expect(SettingsWindowController.canNavigate(hasSheet: false, leaving: model))
        NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
        #expect(editor.view == nil)
        model.stop()
    }
}

@MainActor
@Test func commandRecoveryWaitsForBothNativeUndos() {
    let model = DraftComparison()
    model.prepare(original: "Café", revision: "Coffee")
    model.clear()
    model.edit("x", side: .original)
    model.edit("y", side: .revision)
    model.undo()
    #expect(model.pair.original == "x" && model.pair.revision == "y")
    model.edit("", side: .original)
    #expect(!model.canUndo)
    model.edit("", side: .revision)
    #expect(model.canUndo)
    model.undo()
    #expect(model.pair.original == "Café" && model.pair.revision == "Coffee")
    model.swap()
    model.edit("Cafe\u{301}", side: .revision)
    #expect(!model.canUndo)
    model.undo()
    #expect(model.pair.original == "Coffee")
    model.edit("Café", side: .revision)
    model.undo()
    #expect(model.pair.original == "Café" && model.pair.revision == "Coffee")
    #expect(!model.canUndo)
}

@MainActor
@Test func inputRecoveryBecomesAvailableAfterReversingAnEdit() {
    let model = WorkbenchModel()
    model.edit("Important note")
    model.replaceInput(with: "")
    model.edit("x")
    model.restoreInput()
    #expect(model.input == "x" && !model.canRestore)
    model.edit("")
    #expect(model.canRestore)
    model.restoreInput()
    #expect(model.input == "Important note" && !model.canRestore)
    model.stop()
}

@MainActor
@Test func nativeUndoRestoresOnlyGenuineSampleLabels() throws {
    for side in [DraftComparison.Side.original, .revision] {
        for replaceAll in [false, true] {
            let model = DraftComparison()
            let text = model.pair[side]
            let editor = side == .original ? model.originalEditor : model.revisionEditor
            let scroll = NativeTextPane.makeScrollView()
            let view = try #require(scroll.documentView as? NSTextView)
            let coordinator = NativeTextPane.Coordinator()
            view.delegate = coordinator
            coordinator.editor = editor
            editor.view = view
            defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
            NativeTextPane(text: text, monospaced: false, editor: editor) {
                model.edit($0, side: side, replacingAll: editor.replacingAll)
            }.apply(to: scroll, coordinator: coordinator)
            let length = text.utf16.count
            let target = replaceAll ? NSRange(location: 0, length: length) : NSRange(location: length, length: 0)
            view.insertText("!", replacementRange: target)
            #expect(!model.pair.samples.contains(side))
            coordinator.undo.undo()
            #expect(model.pair.samples.contains(side) && model.pair[side] == text)
            #expect(model.pair.isSample == !replaceAll)
            coordinator.undo.redo()
            #expect(!model.pair.samples.contains(side))
            coordinator.undo.undo()
            if !replaceAll {
                model.edit("New draft", side: side.opposite, replacingAll: true)
                #expect(model.pair[side].isEmpty && model.pair.samples.isEmpty)
            }
        }
    }
    let sample = DraftComparison.Pair.sample
    let imported = DraftComparison()
    imported.prepare(original: sample.original, revision: sample.revision)
    #expect(imported.pair.samples.isEmpty)
    imported.edit("Revision", side: .revision, replacingAll: true)
    #expect(imported.pair.original == sample.original && imported.pair.samples.isEmpty)
}

@MainActor
@Test func wholeSampleReplacementCommitsTheFinalInputMethodText() throws {
    for confirmByUnmarking in [false, true] {
        let model = DraftComparison()
        let editor = model.revisionEditor
        let scroll = NativeTextPane.makeScrollView()
        let view = try #require(scroll.documentView as? NSTextView)
        let coordinator = NativeTextPane.Coordinator()
        view.delegate = coordinator
        coordinator.editor = editor
        editor.view = view
        defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
        let version = model.version
        let sample = model.pair.revision
        NativeTextPane(text: sample, monospaced: false, editor: editor) {
            model.edit($0, side: .revision, replacingAll: editor.replacingAll)
        }.apply(to: scroll, coordinator: coordinator)
        let entire = NSRange(location: 0, length: sample.utf16.count)
        view.setMarkedText("p", selectedRange: NSRange(location: 1, length: 0), replacementRange: entire)
        view.setMarkedText("拼音", selectedRange: NSRange(location: 2, length: 0), replacementRange: view.markedRange())
        #expect(view.hasMarkedText() && model.pair.isSample && model.pair.revision == sample)
        if confirmByUnmarking { view.unmarkText() }
        else { view.insertText("拼音", replacementRange: view.markedRange()) }
        #expect(model.pair.original.isEmpty && model.pair.samples.isEmpty)
        #expect(model.pair.revision == "拼音" && !view.hasMarkedText())
        #expect(model.version == version + 1)
    }
    let model = DraftComparison()
    let original = model.pair.original
    model.edit(original, side: .original, replacingAll: true)
    model.edit("New revision", side: .revision, replacingAll: true)
    #expect(model.pair.original == original && model.pair.samples.isEmpty)
}

@MainActor
@Test func clearingAnIMESelectionCannotSubmitThePreviousRevision() async throws {
    let workbench = WorkbenchModel()
    defer { workbench.stop() }
    try #require(workbench.openOffline(.drafts(original: "old", revision: "new")))
    let model = workbench.comparison
    let editor = model.revisionEditor
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let coordinator = NativeTextPane.Coordinator()
    view.delegate = coordinator
    coordinator.editor = editor
    editor.view = view
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    NativeTextPane(text: model.pair.revision, monospaced: false, editor: editor) {
        model.edit($0, side: .revision, replacingAll: editor.replacingAll)
    }.apply(to: scroll, coordinator: coordinator)
    let version = model.version
    let entire = NSRange(location: 0, length: view.string.utf16.count)
    view.setMarkedText("p", selectedRange: NSRange(location: 1, length: 0), replacementRange: entire)
    view.setMarkedText("", selectedRange: NSRange(), replacementRange: view.markedRange())
    try #require(!view.hasMarkedText() && view.string.isEmpty)
    #expect(!workbench.readyForAction() || model.pair.status == .missing)
    try await waitForAppState { !editor.isComposing }
    #expect(model.version == version + 1 && model.pair.status == .missing)
    #expect(model.pair.original == "old" && model.pair.revision.isEmpty)
    #expect(workbench.readyForAction() && !workbench.acceptReview("new", from: version))
}
