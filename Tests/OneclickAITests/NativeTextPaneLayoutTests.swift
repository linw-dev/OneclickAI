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
    #expect(!window.isVisible && view.visibleRect.origin == .zero)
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

@MainActor
@Test func openingLongJSONShapesRepeatedEmojiConsistently() throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let manager = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    let coordinator = NativeTextPane.Coordinator()
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }

    let prefix = "{\"draft\":\"OPENING"
    let unit = "👨🏾‍💻🇨🇳👨🏽‍🔧e\u{301}a"
    let count = 800
    let text = prefix + String(repeating: unit, count: count) + "\"}"
    let pane = NativeTextPane(text: text, monospaced: true, inset: .zero)
    scroll.frame = NSRect(x: 0, y: 0, width: 540, height: 320)
    scroll.layoutSubtreeIfNeeded()

    func glyphs(_ index: Int) -> [CGGlyph] {
        let length = unit.utf16.count
        let characters = NSRange(location: prefix.utf16.count + index * length, length: length)
        let range = manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
        var ids = [CGGlyph](repeating: 0, count: range.length)
        let actual = manager.getGlyphs(in: range, glyphs: &ids, properties: nil, characterIndexes: nil, bidiLevels: nil)
        return actual == ids.count ? ids : []
    }
    for prior in ["", "中文 🧑🏾‍💻"] {
        NativeTextPane(text: prior, monospaced: true, inset: .zero).apply(to: scroll, coordinator: coordinator)
        pane.apply(to: scroll, coordinator: coordinator)
        manager.ensureLayout(for: container)
        let reference = glyphs(0)
        try #require(!reference.isEmpty)
        let same = (1..<count).allSatisfy { glyphs($0) == reference }
        #expect(same)
        #expect(WorkbenchText.equal(WorkbenchText.snapshot(view.string), text))
    }
}
