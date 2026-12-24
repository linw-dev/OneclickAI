import AppKit
import Testing
@testable import OneclickAI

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

    func glyphs(_ index: Int) -> [CGGlyph] {
        let length = unit.utf16.count
        let characters = NSRange(location: prefix.utf16.count + index * length, length: length)
        let range = manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
        var ids = [CGGlyph](repeating: 0, count: range.length)
        let actual = manager.getGlyphs(in: range, glyphs: &ids, properties: nil, characterIndexes: nil, bidiLevels: nil)
        return actual == ids.count ? ids : []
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
        let reference = glyphs(0)
        try #require(!reference.isEmpty)
        let mismatch = (1..<count).first { glyphs($0) != reference }
        let actual = mismatch.map(glyphs) ?? reference
        #expect(mismatch == nil, "Replaced \(prior.utf16.count) UTF-16 units with \(next.utf16.count), glyphs \(actual) vs \(reference)")
        #expect(WorkbenchText.equal(WorkbenchText.snapshot(view.string), next))
        #expect((window?.firstResponder === view) == (mount == .focused))
    }
}
