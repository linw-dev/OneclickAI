import AppKit
import OneclickCore
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
private struct DraftPane {
    let scroll = NativeTextPane.makeScrollView()
    let coordinator = NativeTextPane.Coordinator()
    let window: NSWindow
    let view: NSTextView

    init(_ text: String, editor: NativeTextPane.Editor) throws {
        let area = NSRect(x: 0, y: 0, width: 450, height: 220)
        window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = scroll
        window.setContentSize(area.size)
        view = try #require(scroll.documentView as? NSTextView)
        view.delegate = coordinator
        coordinator.editor = editor
        editor.view = view
        NativeTextPane(text: text, monospaced: false, editor: editor)
            .apply(to: scroll, coordinator: coordinator)
        scroll.layoutSubtreeIfNeeded()
    }

    func visibleCharacters() -> NSRange {
        scroll.layoutSubtreeIfNeeded()
        guard let manager = view.layoutManager, let container = view.textContainer,
              !view.visibleRect.isEmpty else { return NSRange() }
        let rect = view.visibleRect.offsetBy(dx: -view.textContainerOrigin.x, dy: -view.textContainerOrigin.y)
        let glyphs = manager.glyphRange(forBoundingRect: rect, in: container)
        return manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
    }

    func shows(_ index: Int) -> Bool {
        NSLocationInRange(index, visibleCharacters())
    }

    func checkTopSelection(_ target: NSRange, sourceLocation: SourceLocation = #_sourceLocation) {
        let visible = visibleCharacters()
        let rect = view.visibleRect
        let state = "selection \(view.selectedRange()), visible UTF-16 \(visible), viewport \(rect), " +
            "clip \(scroll.contentView.bounds), text origin \(view.textContainerOrigin)"
        #expect(view.selectedRange() == target, "\(state)", sourceLocation: sourceLocation)
        #expect(NSLocationInRange(target.location, visible), "\(state)", sourceLocation: sourceLocation)
        #expect(rect.minY == 0, "\(state)", sourceLocation: sourceLocation)
    }

    func close() {
        NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
        window.contentView = nil
        window.close()
    }
}

@MainActor
@Test(arguments: [nil, DraftComparison.Side.original, .revision])
func anOutgoingEditorKeepsItsLastSelectionThroughAStaleRedraw(side: DraftComparison.Side?) throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let draft = "Cafe\u{301}\r\n🌱"
    let editor: NativeTextPane.Editor
    if let side {
        try #require(model.openOffline(.drafts(original: draft, revision: draft)))
        editor = side == .original ? model.comparison.originalEditor : model.comparison.revisionEditor
    } else {
        model.replaceInput(with: draft)
        editor = model.inputEditor
    }
    let pane = try DraftPane(draft, editor: editor)
    let old = NativeTextPane(text: draft, monospaced: false, editor: editor) { text in
        if let side { model.comparison.edit(text, side: side) } else { model.edit(text) }
    }
    old.apply(to: pane.scroll, coordinator: pane.coordinator)
    pane.view.insertText("甲", replacementRange: NSRange(location: draft.utf16.count, length: 0))
    let selected = ["e\u{301}", "🌱"].map { NSValue(range: (draft as NSString).range(of: $0)) }
    pane.view.setSelectedRanges(selected, affinity: .upstream, stillSelecting: false)
    try #require(pane.view.selectedRanges == selected)
    let affinity = pane.view.selectionAffinity
    model.select(side == nil ? .compare : .local)
    // SwiftUI may deliver the last value from before the edit on removal.
    old.apply(to: pane.scroll, coordinator: pane.coordinator)
    #expect(pane.view.string.utf8.elementsEqual((draft + "甲").utf8))
    // Dismantling can also clear the native selection independently of text.
    pane.view.setSelectedRange(NSRange())
    pane.close()

    model.select(side == nil ? .local : .compare)
    let text = side.map { model.comparison.pair[$0] } ?? model.input
    try #require(text.utf8.elementsEqual((draft + "甲").utf8))
    let returned = try DraftPane(text, editor: editor)
    defer { returned.close() }
    #expect(returned.view.selectedRanges == selected)
    #expect(returned.view.selectionAffinity == affinity)
}

@MainActor
@Test func returningWithoutDismantlingKeepsNewerNavigationAndUndo() throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let draft = "Café\r\n🌱"
    model.replaceInput(with: draft)
    let pane = try DraftPane(draft, editor: model.inputEditor)
    let current = WorkbenchView(model: model).inputEditorPane
    current.apply(to: pane.scroll, coordinator: pane.coordinator)
    pane.view.setSelectedRange((draft as NSString).range(of: "🌱"))
    model.select(.compare)
    NativeTextPane(text: "stale", monospaced: false, editor: model.inputEditor)
        .apply(to: pane.scroll, coordinator: pane.coordinator)
    model.select(.local)
    try #require(model.inputEditor.view === pane.view)
    #expect(WorkbenchText.equal(pane.view.string, draft))
    let manager = pane.coordinator.undo
    manager.groupsByEvent = false
    manager.beginUndoGrouping()
    pane.view.insertText("甲", replacementRange: NSRange())
    pane.view.breakUndoCoalescing()
    manager.endUndoGrouping()
    #expect(WorkbenchText.equal(model.input, "甲" + draft))
    try #require(manager.canUndo)
    manager.undo()
    #expect(WorkbenchText.equal(model.input, draft))
    let next = (draft as NSString).range(of: "Café")
    pane.view.setSelectedRange(next)
    model.select(.compare)
    pane.close()
    model.select(.local)
    let returned = try DraftPane(model.input, editor: model.inputEditor)
    defer { returned.close() }
    #expect(returned.view.selectedRange() == next)
}

@MainActor
@Test(arguments: [false, true])
func replacingAnEditorAfterAQuickRoundTripPreservesSelection(overlap: Bool) throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let text = "Cafe\u{301}\r\n🌱"
    let selected = (text as NSString).range(of: "🌱")
    model.replaceInput(with: text)
    let (scroll, coordinator, view) = try preload(text, in: model.inputEditor)
    try #require(view.window == nil)
    view.setSelectedRange(selected)
    model.select(.compare)
    if !overlap { view.setSelectedRange(NSRange()) }
    model.select(.local)
    if !overlap { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    let next = try DraftPane(model.input, editor: model.inputEditor)
    defer { next.close() }
    if overlap { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    #expect(model.inputEditor.view === next.view)
    #expect(next.view.selectedRange() == selected)
}

private enum LateEdit: CaseIterable { case insert, undo, notification }

@MainActor
@Test(arguments: LateEdit.allCases)
private func outgoingEditorCannotPublishALateEditOrUndo(_ edit: LateEdit) throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let text = "Cafe\u{301}\r\n🌱"
    model.replaceInput(with: text)
    let pane = try DraftPane(text, editor: model.inputEditor)
    defer { pane.close() }
    let workbench = WorkbenchView(model: model)
    workbench.inputEditorPane.apply(to: pane.scroll, coordinator: pane.coordinator)
    let manager = pane.coordinator.undo
    manager.groupsByEvent = false
    manager.beginUndoGrouping()
    pane.view.insertText("甲", replacementRange: NSRange())
    pane.view.breakUndoCoalescing()
    manager.endUndoGrouping()
    let expected = "甲" + text
    try #require(WorkbenchText.equal(model.input, expected))
    try #require(manager.canUndo)
    model.select(.compare)
    switch edit {
    case .notification:
        // A direct storage update can report completion without another
        // request to the delegate for permission to change this range.
        pane.view.textStorage?.replaceCharacters(in: NSRange(), with: "迟")
        pane.view.didChangeText()
    case .undo:
        manager.undo()
    case .insert:
        manager.beginUndoGrouping()
        pane.view.insertText("迟", replacementRange: NSRange())
        pane.view.breakUndoCoalescing()
        manager.endUndoGrouping()
    }
    #expect(WorkbenchText.equal(model.input, expected))
    model.select(.local)
    workbench.inputEditorPane.apply(to: pane.scroll, coordinator: pane.coordinator)
    #expect(WorkbenchText.equal(pane.view.string, expected))
    #expect(WorkbenchText.equal(model.input, expected))
}

@MainActor
@Test func returningToCompareRestoresEachSelectionAndReadingPosition() async throws {
    let text = "First\r\n" + String(repeating: "漢字 👩🏽‍💻 e\u{301}\r\n", count: 900) + "Last"
    let start = (text as NSString).range(of: "First")
    let end = (text as NSString).range(of: "Last")
    let left = NativeTextPane.Editor()
    let right = NativeTextPane.Editor()
    let first = try DraftPane(text, editor: left)
    let second = try DraftPane(text, editor: right)
    first.view.setSelectedRange(start)
    first.view.scrollRangeToVisible(end)
    second.view.setSelectedRange(end)
    second.view.scrollRangeToVisible(end)
    // On older AppKit versions the viewport can start moving before the
    // requested text is visible. Save the position a reader would see.
    try await waitForAppState { first.shows(end.location) && second.shows(end.location) }
    try #require(first.view.visibleRect.minY > 0 && second.view.visibleRect.minY > 0)
    let visible = first.visibleCharacters()
    let reading = visible.location + visible.length / 2
    first.close()
    second.close()
    #expect(left.view == nil && right.view == nil)

    let a = try DraftPane(text, editor: left)
    let b = try DraftPane(text, editor: right)
    defer {
        a.close()
        b.close()
    }
    #expect(a.view.selectedRange() == start && b.view.selectedRange() == end)
    try await waitForAppState { a.shows(reading) && b.shows(end.location) }
    #expect(a.view.visibleRect.minY > 0 && b.view.visibleRect.minY > 0)
    #expect(a.view.selectedRange() == start && b.view.selectedRange() == end)
    #expect(a.shows(reading) && b.shows(end.location))
}

@MainActor
@Test func returningToADifferentDraftOrLeavingCompositionDiscardsOldPositions() throws {
    let editor = NativeTextPane.Editor()
    let original = "a\u{323}\u{301} review"
    let replacement = "a\u{301}\u{323} review"
    try #require(original == replacement && !WorkbenchText.equal(original, replacement))
    let first = try DraftPane(original, editor: editor)
    first.view.setSelectedRange((original as NSString).range(of: "review"))
    first.close()

    let other = try DraftPane(replacement, editor: editor)
    #expect(other.view.selectedRange() == NSRange())
    let target = (replacement as NSString).range(of: "review")
    other.view.setMarkedText("pin", selectedRange: NSRange(location: 3, length: 0), replacementRange: target)
    try #require(other.view.hasMarkedText())
    other.close()

    let reopened = try DraftPane(replacement, editor: editor)
    defer { reopened.close() }
    #expect(!reopened.view.hasMarkedText() && reopened.view.selectedRange() == NSRange())
    #expect(WorkbenchText.equal(WorkbenchText.snapshot(reopened.view.string), replacement))
}

@MainActor
@Test func anExplicitSelectionSupersedesTheDeferredScroll() async throws {
    let text = String(repeating: "Review 👩🏽‍💻\n", count: 800) + "End"
    let editor = NativeTextPane.Editor()
    let first = try DraftPane(text, editor: editor)
    let end = (text as NSString).range(of: "End")
    editor.focus(selecting: end)
    first.close()

    let second = try DraftPane(text, editor: editor)
    defer { second.close() }
    try #require(second.view.selectedRange() == end)
    let next = NSRange(location: 0, length: 6)
    editor.focus(selecting: next)
    await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
    }
    // Keep the final geometry in the failure report even on a timeout.
    defer { second.checkTopSelection(next) }
    try await waitForAppState { second.shows(next.location) && second.view.visibleRect.minY == 0 }
}

@MainActor
@Test func selectingAnAlreadyVisibleFirstWordRestoresTheTopInset() throws {
    let editor = NativeTextPane.Editor()
    let pane = try DraftPane(String(repeating: "Review this draft\n", count: 100), editor: editor)
    defer { pane.close() }
    let first = NSRange(location: 0, length: 6)
    try #require(pane.shows(first.location))
    pane.view.scroll(NSPoint(x: 0, y: 5))
    try #require(pane.shows(first.location) && pane.view.visibleRect.minY > 0)
    editor.focus(selecting: first)
    pane.checkTopSelection(first)
}

@MainActor
@Test func explicitlyReselectingTheSameRangeCancelsTheOldReadingAnchor() async throws {
    let text = String(repeating: "Review 👩🏽‍💻\n", count: 800) + "End"
    let editor = NativeTextPane.Editor()
    let start = NSRange(location: 0, length: 6)
    let end = (text as NSString).range(of: "End")
    do {
        let first = try DraftPane(text, editor: editor)
        defer { first.close() }
        first.view.setSelectedRange(start)
        first.view.scrollRangeToVisible(end)
        try await waitForAppState { first.shows(end.location) && !first.shows(start.location) }
    }

    let second = try DraftPane(text, editor: editor)
    defer { second.close() }
    try #require(second.view.selectedRange() == start)
    editor.focus(selecting: start)
    await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
    }
    second.checkTopSelection(start)
}

@MainActor
@Test func multipleRangesAndAnInsertionPointSurviveOnlyAnUnchangedDraft() throws {
    let text = "One 👩🏽‍💻\r\n漢字 e\u{301} Two"
    let editor = NativeTextPane.Editor()
    let selections = ["One", "Two"].map { NSValue(range: (text as NSString).range(of: $0)) }
    let first = try DraftPane(text, editor: editor)
    first.view.setSelectedRanges(selections, affinity: .upstream, stillSelecting: false)
    try #require(first.view.selectedRanges == selections)
    first.close()

    let second = try DraftPane(text, editor: editor)
    #expect(second.view.selectedRanges == selections)
    let caret = NSRange(location: (text as NSString).range(of: "漢字").location, length: 0)
    second.view.setSelectedRange(caret)
    second.close()
    let third = try DraftPane(text, editor: editor)
    #expect(third.view.selectedRange() == caret)
    third.close()

    let empty = try DraftPane("", editor: editor)
    defer { empty.close() }
    NativeTextPane(text: text, monospaced: false, editor: editor)
        .apply(to: empty.scroll, coordinator: empty.coordinator)
    #expect(empty.view.selectedRange() == NSRange())
}

@MainActor
@Test(arguments: [false, true], [false, true])
func adoptingFormattedJSONPreservesTheExactOccurrenceAndRestoresTheDraft(caret: Bool, reviewed: Bool) async throws {
    let value = "👩🏾‍💻  e\u{301}"
    let row = "{\"k\":1.20e+03,\"k\":\"" + value + "\",\"escaped\":\"\\u0041\"},"
    let input = "\u{feff}[\r\n" + String(repeating: row, count: 180) + "false ]"
    let model = WorkbenchModel()
    defer { model.stop() }
    model.select(.formatJSON)
    model.replaceInput(with: input)
    try await waitForAppState { model.hasCompletedChanges }
    let output = model.result
    let pane = try DraftPane(input, editor: model.inputEditor)
    defer { pane.close() }
    func draw() {
        NativeTextPane(text: model.input, monospaced: true, inset: .zero, editor: model.inputEditor, onEdit: model.edit)
            .apply(to: pane.scroll, coordinator: pane.coordinator)
    }
    func lastOccurrence(_ text: String) -> NSRange {
        var range = (text as NSString).range(of: value, options: [.backwards, .literal])
        if caret { range.length = 0 }
        return range
    }
    let before = lastOccurrence(input), after = lastOccurrence(output)
    try #require(before.location != NSNotFound && after.location != NSNotFound && before != after)
    draw()
    model.inputEditor.focus(selecting: before)
    try await waitForAppState { pane.shows(before.location) }
    if reviewed {
        let request = try #require(model.reviewResult())
        try #require(model.acceptResult(output, from: request))
    } else {
        try #require(model.useResultAsInput())
    }
    draw()
    try #require(pane.view.selectedRange() == after)
    try await waitForAppState { pane.shows(after.location) }
    #expect(pane.view.accessibilitySelectedTextRange() == after)
    #expect(WorkbenchText.equal(WorkbenchText.snapshot(pane.view.string), output))
    #expect(model.canRestore && !pane.coordinator.undo.canUndo)
    model.restoreInput()
    draw()
    try #require(pane.view.selectedRange() == before)
    try await waitForAppState { pane.shows(before.location) }
    #expect(WorkbenchText.equal(WorkbenchText.snapshot(pane.view.string), input))
    #expect(!model.canRestore && !pane.window.isVisible)
}

private enum ReviewEntry: CaseIterable {
    case tools, compare, compareBeforeRedraw
}

@MainActor
@Test(arguments: ReviewEntry.allCases)
private func restoringReviewedInputReturnsToTheSelectedJSONOccurrences(_ entry: ReviewEntry) async throws {
    let value = "Cafe\u{301} 👩🏽‍💻"
    let input = "[\"\(value)\",\"\(value)\",\"\(value)\"]"
    let edited = "[\"\(value)\",\"修订\",\"\(value)\"]"
    func occurrences(_ text: String) -> [NSValue] {
        let text = text as NSString
        return [NSValue(range: text.range(of: value, options: .literal)),
                NSValue(range: text.range(of: value, options: [.literal, .backwards]))]
    }

    let model = WorkbenchModel()
    defer { model.stop() }
    model.select(.formatJSON)
    model.replaceInput(with: input)
    try await waitForAppState { model.hasCompletedChanges }
    let original = entry == .tools ? input : model.result
    let first = try DraftPane(input, editor: model.inputEditor)
    first.view.setSelectedRanges(occurrences(input), affinity: .downstream, stillSelecting: false)
    let pane: DraftPane
    if entry != .tools {
        try #require(model.useResultAsInput())
        // Compare can unmount either an updated view or the previous one
        // while the formatted draft is waiting for its first layout.
        if entry == .compare {
            NativeTextPane(text: original, monospaced: true, editor: model.inputEditor)
                .apply(to: first.scroll, coordinator: first.coordinator)
            try #require(first.view.selectedRanges == occurrences(original))
        }
        try #require(model.openOffline(.drafts(original: input, revision: original)))
        first.close()
        try #require(model.acceptReview(edited, from: model.comparison.version))
        pane = try DraftPane(model.input, editor: model.inputEditor)
    } else {
        let review = try #require(model.reviewResult())
        try #require(model.acceptResult(edited, from: review))
        pane = first
        NativeTextPane(text: model.input, monospaced: true, editor: model.inputEditor)
            .apply(to: pane.scroll, coordinator: pane.coordinator)
    }
    defer { pane.close() }
    #expect(WorkbenchText.equal(pane.view.string, edited))
    #expect(pane.view.selectedRange() == NSRange())
    model.restoreInput()
    NativeTextPane(text: model.input, monospaced: true, editor: model.inputEditor)
        .apply(to: pane.scroll, coordinator: pane.coordinator)
    #expect(WorkbenchText.equal(pane.view.string, original))
    #expect(pane.view.selectedRanges == occurrences(original))
    #expect(!model.canRestore)
}

@MainActor
@Test func aNewImportCannotInheritPendingJSONNavigation() async throws {
    let input = #"{"item":[1,2,3],"note":"same"}"#
    let model = WorkbenchModel()
    defer { model.stop() }
    model.select(.formatJSON)
    model.replaceInput(with: input)
    try await waitForAppState { model.hasCompletedChanges }
    let output = model.result
    let pane = try DraftPane(input, editor: model.inputEditor)
    defer { pane.close() }
    model.inputEditor.focus(selecting: (input as NSString).range(of: "same"))
    try #require(model.useResultAsInput())
    model.replaceInput(with: "another draft")
    model.replaceInput(with: output)
    NativeTextPane(text: model.input, monospaced: true, editor: model.inputEditor)
        .apply(to: pane.scroll, coordinator: pane.coordinator)
    #expect(pane.view.selectedRange() == NSRange())
    #expect(WorkbenchText.equal(WorkbenchText.snapshot(pane.view.string), output))
}

@MainActor
@Test(arguments: [false, true])
func jsonNavigationKeepsTheNewBookmarkWhenCompareOpensBeforeRedraw(staleRefresh: Bool) async throws {
    let input = #"[{"title":"repeat"},{"title":"repeat"}]"#
    let model = WorkbenchModel()
    defer { model.stop() }
    model.select(.formatJSON)
    model.replaceInput(with: input)
    try await waitForAppState { model.hasCompletedChanges }
    let output = model.result
    func target(_ value: String) -> NSRange {
        (value as NSString).range(of: "repeat", options: [.literal, .backwards])
    }
    let pane = try DraftPane(input, editor: model.inputEditor)
    model.inputEditor.focus(selecting: target(input))
    try #require(model.useResultAsInput())
    if staleRefresh {
        NativeTextPane(text: input, monospaced: true, editor: model.inputEditor)
            .apply(to: pane.scroll, coordinator: pane.coordinator)
    }
    // Dismantle the editor before it renders the formatted replacement.
    model.select(.compare)
    pane.close()
    model.select(.local)
    let formatted = try DraftPane(model.input, editor: model.inputEditor)
    #expect(formatted.view.selectedRange() == target(output))

    model.restoreInput()
    if staleRefresh {
        NativeTextPane(text: output, monospaced: true, editor: model.inputEditor)
            .apply(to: formatted.scroll, coordinator: formatted.coordinator)
    }
    model.select(.compare)
    formatted.close()
    model.select(.local)
    let restored = try DraftPane(model.input, editor: model.inputEditor)
    defer { restored.close() }
    #expect(restored.view.selectedRange() == target(input))
    #expect(WorkbenchText.equal(WorkbenchText.snapshot(restored.view.string), input))
}

@MainActor
@Test func jsonNavigationMapsUnsortedTokensAndRejectsInvalidOffsets() throws {
    let before = "\u{feff}" + #"{"a":["x  y","Café","👩🏽‍💻","x  y"]}"#
    let raw = try TextTool.formatJSON.apply(to: before)
    func fields(_ text: String) -> [NSRange] {
        let string = text as NSString
        let title = string.range(of: #""a""#)
        let end = string.range(of: "x  y", options: [.literal, .backwards])
        let open = string.range(of: "[")
        let emoji = string.range(of: "👩🏽‍💻", options: .literal)
        return [end, title, open, emoji, NSRange(location: emoji.location, length: 0),
                NSRange(location: string.length, length: 0)]
    }
    #expect(JSONSelection.formatted(fields(before), from: before, to: raw) == fields(raw))
    for bad in [NSRange(location: NSNotFound, length: 0), NSRange(location: -1, length: 0),
                NSRange(location: before.utf16.count, length: 1), NSRange(location: 2, length: Int.max)] {
        #expect(JSONSelection.formatted([bad], from: before, to: raw) == nil)
    }
}

@MainActor
@Test func jsonSelectionDoesNotSplitASurrogateAndHonorsBothEdgesOfIndentation() throws {
    let before = "\u{feff}\t[\"🪴\",0]"
    let after = try TextTool.formatJSON.apply(to: before)
    let origin = (before as NSString).range(of: "🪴")
    let destination = (after as NSString).range(of: "🪴")
    try #require(origin.length == 2 && destination.length == 2)
    let half = origin.location + 1
    for invalid in [NSRange(location: half, length: 0), NSRange(location: 0, length: half)] {
        #expect(JSONSelection.formatted([invalid], from: before, to: after) == nil)
    }
    let comma = (before as NSString).range(of: ",")
    let zero = (after as NSString).range(of: "0")
    let caret = NSRange(location: NSMaxRange(comma), length: 0)
    let source = [origin, comma, caret, NSRange(location: 0, length: 2)]
    let expected = [destination, (after as NSString).range(of: ","),
                    NSRange(location: zero.location, length: 0), NSRange()]
    #expect(JSONSelection.formatted(source, from: before, to: after) == expected)
}

@MainActor
@Test func deepJSONSelectionTracksTheLastRepeatedField() throws {
    let row = #"{"k":"last","k":"👩🏽‍💻  last"}"#
    let before = String(repeating: "[", count: 500) + row + "," + row + String(repeating: "]", count: 500)
    let after = try TextTool.formatJSON.apply(to: before)
    func last(_ text: String) -> NSRange {
        (text as NSString).range(of: "last", options: [.literal, .backwards])
    }
    #expect(JSONSelection.formatted([last(before)], from: before, to: after) == [last(after)])
}

@MainActor
@Test func scrollingARemountedPaneDoesNotLoseToItsPreviousAnchor() async throws {
    let rows = String(repeating: "ملاحظات الاجتماع · Verify with the owner.\r\n", count: 90)
    let text = rows + "Current selection\r\n" + rows + "End"
    let target = (text as NSString).range(of: "Current selection")
    let editor = NativeTextPane.Editor()
    do {
        let first = try DraftPane(text, editor: editor)
        defer { first.close() }
        editor.focus(selecting: target)
        try await waitForAppState { first.shows(target.location) }
    }

    let mounted = try DraftPane(text, editor: editor)
    defer { mounted.close() }
    try #require(mounted.view.selectedRange() == target)
    // A scroll leaves the selection intact, unlike an explicit new focus.
    mounted.view.scroll(.zero)
    await withCheckedContinuation { turn in DispatchQueue.main.async { turn.resume() } }
    #expect(mounted.shows(0) && mounted.view.selectedRange() == target)
}

@MainActor
private func savedReadingPosition(away: Bool = false) async throws -> (String, NSRange, NativeTextPane.Editor) {
    let rows = String(repeating: "Check the release with the team.\r\n", count: 151)
    let text = rows + "Current selection\r\n" + rows + "End"
    let target = (text as NSString).range(of: "Current selection")
    let editor = NativeTextPane.Editor()
    let first = try DraftPane(text, editor: editor)
    defer { first.close() }
    editor.focus(selecting: target)
    try await waitForAppState { first.shows(target.location) }
    if away {
        first.view.setSelectedRange(NSRange())
        let visible = first.visibleCharacters()
        try #require(!NSLocationInRange(0, visible))
        return (text, NSRange(location: visible.location + visible.length / 2, length: 0), editor)
    }
    return (text, target, editor)
}

@MainActor
private func displayedDraftRange(_ view: NSTextView, in host: NSView) throws -> NSRange {
    host.layoutSubtreeIfNeeded()
    let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: image)
    let manager = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    let rect = view.visibleRect.offsetBy(dx: -view.textContainerOrigin.x, dy: -view.textContainerOrigin.y)
    let glyphs = manager.glyphRange(forBoundingRectWithoutAdditionalLayout: rect, in: container)
    return manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
}

@MainActor
@Test func hostedDraftRestoresBeforeItsFirstFrameAndHonorsAnImmediateScroll() async throws {
    let (text, target, editor) = try await savedReadingPosition()
    let bounds = NSRect(x: 0, y: 0, width: 358, height: 295)
    let host = NSHostingView(rootView: NativeTextPane(text: text, monospaced: false, editor: editor))
    host.sizingOptions = []
    host.frame = bounds
    host.layoutSubtreeIfNeeded()
    let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.contentView = nil; window.close() }
    window.contentView = host
    window.setContentSize(bounds.size)
    host.layoutSubtreeIfNeeded()
    let view = try #require(editor.view)
    let visible = try displayedDraftRange(view, in: host)
    #expect(NSLocationInRange(target.location, visible))

    view.scroll(.zero)
    await withCheckedContinuation { turn in DispatchQueue.main.async { turn.resume() } }
    host.layoutSubtreeIfNeeded()
    #expect(view.visibleRect.minY == 0 && view.selectedRange() == target)
}

@MainActor
private func preload(_ text: String, in editor: NativeTextPane.Editor) throws
    -> (NSScrollView, NativeTextPane.Coordinator, NSTextView) {
    let scroll = NativeTextPane.makeScrollView()
    let coordinator = NativeTextPane.Coordinator()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    coordinator.editor = editor
    editor.view = view
    NativeTextPane(text: text, monospaced: false, editor: editor).apply(to: scroll, coordinator: coordinator)
    return (scroll, coordinator, view)
}

@MainActor
@Test(arguments: [false, true])
func aPendingBookmarkBelongsOnlyToTheUnchangedDraft(replaced: Bool) async throws {
    let (text, target, editor) = try await savedReadingPosition()
    let (scroll, coordinator, view) = try preload(text, in: editor)
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    if replaced {
        // The same selection and bytes can belong to another import.
        for value in ["Another draft", text] {
            NativeTextPane(text: value, monospaced: false, editor: editor).apply(to: scroll, coordinator: coordinator)
        }
        view.setSelectedRange(target)
    } else {
        // A single main-queue turn is no guarantee that the window is ready.
        await withCheckedContinuation { turn in DispatchQueue.main.async { turn.resume() } }
    }
    let bounds = NSRect(x: 0, y: 0, width: 358, height: 295)
    let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.contentView = nil; window.close() }
    window.contentView = scroll
    window.setContentSize(bounds.size)
    scroll.layoutSubtreeIfNeeded()
    await withCheckedContinuation { turn in DispatchQueue.main.async { turn.resume() } }
    #expect(view.selectedRange() == target && view.string == text)
    let visible = try displayedDraftRange(view, in: scroll)
    #expect(NSLocationInRange(replaced ? 0 : target.location, visible))
}

@MainActor
@Test(arguments: [false, true])
func anUnseenEditorKeepsTheReadingPassageUntilExplicitNavigation(redirected: Bool) async throws {
    let (text, reading, editor) = try await savedReadingPosition(away: true)
    do {
        let (scroll, coordinator, view) = try preload(text, in: editor)
        defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
        try #require(view.window == nil && view.selectedRange() == NSRange())
        if redirected { editor.focus(selecting: NSRange()) }
    }

    let mounted = try DraftPane(text, editor: editor)
    defer { mounted.close() }
    let visible = try displayedDraftRange(mounted.view, in: mounted.scroll)
    #expect(NSLocationInRange(redirected ? 0 : reading.location, visible))
    #expect(mounted.view.selectedRange() == NSRange())
}

@MainActor
@Test(arguments: [false, true])
func resizingAtTheEndOfADraftFollowsTheLastLineUntilTheReaderScrollsAway(caret: Bool) async throws {
    let text = String(repeating: "Review this proposal.\r\n", count: 100) + "End"
    let editor = NativeTextPane.Editor()
    let pane = try DraftPane(text, editor: editor)
    defer { pane.close() }
    let end = (text as NSString).range(of: "End")
    let selection = caret ? NSRange(location: NSMaxRange(end), length: 0) : NSRange(location: 0, length: 6)
    pane.view.setSelectedRange(selection)
    pane.view.scrollToEndOfDocument(nil)
    try await waitForAppState { pane.shows(end.location) && pane.view.visibleRect.minY > 0 }

    pane.window.setContentSize(NSSize(width: 360, height: 140))
    let resized = try displayedDraftRange(pane.view, in: pane.scroll)
    #expect(NSLocationInRange(end.location, resized))

    pane.view.scroll(.zero)
    pane.window.setContentSize(NSSize(width: 418, height: 180))
    await withCheckedContinuation { turn in DispatchQueue.main.async { turn.resume() } }
    let after = try displayedDraftRange(pane.view, in: pane.scroll)
    #expect(NSLocationInRange(0, after))
    #expect(editor.view === pane.view && pane.view.selectedRange() == selection)
    #expect(pane.view.string == text && !pane.coordinator.undo.canUndo)
}
