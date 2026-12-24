import AppKit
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
