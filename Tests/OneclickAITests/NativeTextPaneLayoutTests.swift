import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test func aMountedTextPaneKeepsTheExactUnicodeRepresentation() throws {
    let editor = NativeTextPane.Editor()
    func pane(_ value: String) -> NativeTextPane {
        NativeTextPane(text: value, monospaced: false, editor: editor)
    }
    let host = NSHostingView(rootView: pane("Café"))
    host.frame = NSRect(x: 0, y: 0, width: 460, height: 230)
    host.layoutSubtreeIfNeeded()
    let view = try #require(editor.view)

    // Canonically equivalent strings can even have the same byte count.
    for value in ["Cafe\u{301}", "Café", "a\u{301}\u{327}", "a\u{327}\u{301}"] {
        host.rootView = pane(value)
        host.layoutSubtreeIfNeeded()
        #expect(editor.view === view)
        #expect(view.string.utf8.elementsEqual(value.utf8))
    }
}

@MainActor
@Test func mountingAnOutputBeforeItHasWidthKeepsTheTopInset() throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let coordinator = NativeTextPane.Coordinator()
    let area = NSRect(x: 0, y: 0, width: 540, height: 320)
    let window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer {
        NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
        window.close()
    }

    scroll.frame = .zero
    let text = "{\"draft\":\"" + String(repeating: "提案 👩🏽‍💻 e\u{301} sample ", count: 512) + "\"}"
    try #require(scroll.contentView.bounds.isEmpty)
    NativeTextPane(text: text, monospaced: true).apply(to: scroll, coordinator: coordinator)
    window.contentView = scroll
    window.setContentSize(area.size)
    scroll.layoutSubtreeIfNeeded()
    #expect(!window.isVisible)
    #expect(view.visibleRect.origin == .zero)
    #expect(view.usesFindBar && view.isSelectable && !view.isEditable)

    let end = NSRange(location: text.utf16.count - 2, length: 2)
    view.setSelectedRange(end)
    view.scrollRangeToVisible(end)
    try #require(view.visibleRect.minY > 0)
    NativeTextPane(text: "[\(text)]", monospaced: true).apply(to: scroll, coordinator: coordinator)
    #expect(view.visibleRect.origin == .zero && view.selectedRange() == NSRange())
}

@MainActor
@Test func replacingAFallbackFontDraftMatchesFreshTextStorage() throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let storage = try #require(view.textStorage)
    let coordinator = NativeTextPane.Coordinator()
    let editor = NativeTextPane.Editor()
    editor.view = view
    coordinator.editor = editor
    view.delegate = coordinator
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }

    var edits = 0
    func show(_ text: String) {
        NativeTextPane(text: text, monospaced: true, editor: editor) { _ in edits += 1 }
            .apply(to: scroll, coordinator: coordinator)
    }
    func runCount() -> Int {
        var count = 0
        storage.enumerateAttributes(in: NSRange(location: 0, length: storage.length)) { _, _, _ in count += 1 }
        return count
    }
    let text = "{\"draft\":\"" + String(repeating: "AB 123 设计 👩🏽‍💻 e\u{301} ", count: 200) + "\"}"
    show(text)
    let fresh = NSAttributedString(attributedString: storage)
    let runs = runCount()
    for prior in ["👨🏿‍💻 draft", "周五 draft"] {
        show(prior)
        view.setSelectedRange((prior as NSString).range(of: "draft"))
        show(text)
        let matchesFresh = storage.isEqual(to: fresh)
        #expect(matchesFresh)
        #expect(runCount() == runs)
        #expect(view.selectedRange() == NSRange() && edits == 0)
        #expect(WorkbenchText.equal(WorkbenchText.snapshot(view.string), text))
    }
}

/// Exercise the caret path without presenting a window or taking focus from other apps.
@MainActor
private final class FocusedTextWindow: NSWindow {
    var active = false
    override var isKeyWindow: Bool { active }
    override var isMainWindow: Bool { active }
    override var isVisible: Bool { active || super.isVisible }
    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        if place == .out { super.order(place, relativeTo: otherWin) }
    }
}

@MainActor
private func glyphs(in manager: NSLayoutManager, for characters: NSRange) -> [CGGlyph] {
    let range = manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
    var ids = [CGGlyph](repeating: 0, count: range.length)
    let actual = manager.getGlyphs(in: range, glyphs: &ids, properties: nil, characterIndexes: nil, bidiLevels: nil)
    return actual == ids.count ? ids : []
}

enum TextPaneMount: CaseIterable, Sendable { case detached, mounted, focused }

@MainActor
@Test(arguments: TextPaneMount.allCases, [false, true])
func openingLongJSONShapesRepeatedEmojiConsistently(mount: TextPaneMount, editable: Bool) throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let manager = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    let coordinator = NativeTextPane.Coordinator()
    let editor = editable ? NativeTextPane.Editor() : nil
    let area = NSRect(x: 0, y: 0, width: 340, height: 320)
    let window = mount == .detached ? nil : FocusedTextWindow(contentRect: area, styleMask: .titled,
                                                              backing: .buffered, defer: false)
    window?.isReleasedWhenClosed = false
    window?.active = true
    window?.contentView = scroll
    editor?.view = view
    coordinator.editor = editor
    view.delegate = coordinator
    defer {
        NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
        window?.active = false
        window?.close()
    }
    let prefix = "{\"draft\":\"OPENING"
    let unit = "👨🏾‍💻🇨🇳👨🏽‍🔧e\u{301}a"
    let count = 800
    let text = prefix + String(repeating: unit, count: count) + "\"}"
    scroll.frame = area
    scroll.layoutSubtreeIfNeeded()

    func signature(_ index: Int) -> [CGGlyph] {
        let length = unit.utf16.count
        return glyphs(in: manager, for: NSRange(location: prefix.utf16.count + index * length, length: length))
    }
    let equalLength = String(repeating: "x", count: text.utf16.count)
    let lines = String(repeating: "line\r\n", count: 600)
    for (prior, next) in [("", text), ("中文 🧑🏾‍💻", text), (equalLength, text), (lines, text + "\r\n")] {
        NativeTextPane(text: prior, monospaced: true, inset: .zero, editor: editor)
            .apply(to: scroll, coordinator: coordinator)
        if let window { try #require(window.makeFirstResponder(mount == .focused ? view : nil)) }
        NativeTextPane(text: next, monospaced: true, inset: .zero, editor: editor)
            .apply(to: scroll, coordinator: coordinator)
        #expect(manager.allowsNonContiguousLayout)
        #expect(view.isEditable == editable)
        manager.ensureLayout(for: container)
        let reference = signature(0)
        try #require(!reference.isEmpty)
        let mismatch = (1..<count).first { signature($0) != reference }
        let actual = mismatch.map(signature) ?? reference
        #expect(mismatch == nil, "Replaced \(prior.utf16.count) UTF-16 units with \(next.utf16.count), glyphs \(actual) vs \(reference)")
        #expect(WorkbenchText.equal(WorkbenchText.snapshot(view.string), next))
        #expect((window?.firstResponder === view) == (mount == .focused))
    }
}

@MainActor
@Test(arguments: [true, false])
func lazyGlyphBatchesKeepJoinedEmojiAfterEditsAndUndo(monospaced: Bool) throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let manager = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    let coordinator = NativeTextPane.Coordinator()
    let editor = NativeTextPane.Editor()
    editor.view = view
    coordinator.editor = editor
    view.delegate = coordinator
    coordinator.undo.groupsByEvent = false
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    scroll.frame = NSRect(x: 0, y: 0, width: 340, height: 320)
    scroll.layoutSubtreeIfNeeded()

    let prefix = monospaced ? "Draft comparison " : "First\r\nparagraph "
    let unit = "👨🏾‍💻🇨🇳👨🏽‍🔧e\u{301}a"
    let draft = prefix + String(repeating: unit, count: 800)
    NativeTextPane(text: monospaced ? draft : "", monospaced: monospaced, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    if !monospaced {
        coordinator.undo.beginUndoGrouping()
        view.insertText(draft, replacementRange: NSRange())
        view.breakUndoCoalescing()
        coordinator.undo.endUndoGrouping()
    }

    func check(_ insertion: String) throws {
        let expected = insertion + draft
        let all = NSRange(location: 0, length: expected.utf16.count)
        // A small request can split a surrogate pair at the edge of the
        // initial batch. Repeat after the edit shifts every following index.
        manager.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil)
        manager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
        manager.ensureGlyphs(forCharacterRange: NSRange(location: 0, length: 1))
        manager.ensureLayout(for: container)
        func signature(_ index: Int) -> [CGGlyph] {
            let start = insertion.utf16.count + prefix.utf16.count + index * unit.utf16.count
            let characters = NSRange(location: start, length: unit.utf16.count)
            return glyphs(in: manager, for: characters)
        }
        let reference = signature(0)
        try #require(!reference.isEmpty)
        let mismatch = (1..<800).first { signature($0) != reference }
        #expect(mismatch == nil, "Inserted \(insertion.utf16.count) UTF-16 units")
        #expect(WorkbenchText.equal(WorkbenchText.snapshot(view.string), expected))
    }
    try check("")
    view.setSelectedRange(NSRange())
    coordinator.undo.beginUndoGrouping()
    view.insertText("ab", replacementRange: NSRange())
    coordinator.undo.endUndoGrouping()
    try check("ab")
    coordinator.undo.undo()
    try check("")
    coordinator.undo.redo()
    try check("ab")
}

@MainActor
@Test func appendingToAReadOnlyResultPreservesSupplementaryCharacters() throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let manager = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    let coordinator = NativeTextPane.Coordinator()
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    scroll.frame = NSRect(x: 0, y: 0, width: 340, height: 320)
    scroll.layoutSubtreeIfNeeded()
    let prefix = "Result "
    let unit = "👩🏽‍💻 "
    let first = prefix + String(repeating: unit, count: 30)
    NativeTextPane(text: first, monospaced: false).apply(to: scroll, coordinator: coordinator)
    let selection = NSRange(location: prefix.utf16.count, length: unit.utf16.count)
    view.setSelectedRange(selection)
    let result = first + String(repeating: unit, count: 2_000)
    NativeTextPane(text: result, monospaced: false).apply(to: scroll, coordinator: coordinator)
    manager.ensureLayout(for: container)
    let reference = glyphs(in: manager, for: selection)
    try #require(!reference.isEmpty)
    let mismatch = (1..<2_030).first { index in
        let location = selection.location + index * selection.length
        return glyphs(in: manager, for: NSRange(location: location, length: selection.length)) != reference
    }
    #expect(mismatch == nil)
    #expect(view.selectedRange() == selection && !view.isEditable)
    #expect(WorkbenchText.equal(WorkbenchText.snapshot(view.string), result))
}
