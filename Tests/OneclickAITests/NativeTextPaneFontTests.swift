import AppKit
import Testing
@testable import OneclickAI

private final class AttributeEditCounter: NSObject, NSTextStorageDelegate {
    var count = 0

    func textStorage(
        _ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions,
        range: NSRange, changeInLength: Int
    ) {
        if mask.contains(.editedAttributes) { count += 1 }
    }
}

@MainActor
@Test func redrawingFallbackFontsPreservesAttributesSelectionAndAccessibility() throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let storage = try #require(view.textStorage)
    let coordinator = NativeTextPane.Coordinator()
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    let monitor = AttributeEditCounter()
    let delegate = storage.delegate
    for text in ["周五 review", "👩🏽‍💻 review"] {
        NativeTextPane(text: text, monospaced: false, label: "Draft")
            .apply(to: scroll, coordinator: coordinator)
        let location = (text as NSString).range(of: "review").location
        let selection = NSRange(location: 0, length: location)
        view.setSelectedRange(selection)
        let font = storage.attribute(.font, at: location, effectiveRange: nil) as? NSFont
        #expect(font == NSFont.systemFont(ofSize: 15))

        storage.delegate = monitor
        defer { storage.delegate = delegate }
        monitor.count = 0
        NativeTextPane(text: text, monospaced: false, label: "Result")
            .apply(to: scroll, coordinator: coordinator)
        #expect(monitor.count == 0)
        #expect(view.selectedRange() == selection && view.accessibilityLabel() == "Result")
        view.font = NSFont.systemFont(ofSize: 18)
        #expect(monitor.count > 0)
    }
}

@MainActor
@Test func replacingFallbackTextKeepsTheRequestedFontAfterASizeChange() throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let storage = try #require(view.textStorage)
    let coordinator = NativeTextPane.Coordinator()
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    let editor = NativeTextPane.Editor()
    editor.view = view
    view.delegate = coordinator
    let draft = "会议 draft"
    NativeTextPane(text: draft, monospaced: false, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    let selected = (draft as NSString).range(of: "draft")
    view.setSelectedRange(selected)
    let mono = NSFont.monospacedSystemFont(ofSize: 19, weight: .regular)
    NativeTextPane(text: draft, monospaced: true, pointSize: 19, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    #expect(view.selectedRange() == selected)
    #expect(storage.attribute(.font, at: selected.location, effectiveRange: nil) as? NSFont == mono)

    NativeTextPane(text: "plain", monospaced: true, pointSize: 19, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    #expect(view.font == mono)
    view.font = NSFont.boldSystemFont(ofSize: 22)
    NativeTextPane(text: "plain", monospaced: true, pointSize: 19, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    #expect(view.font == mono)
}

@MainActor
@Test func streamedEnglishUsesTheBaseFontAfterFallbackGlyphs() throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let storage = try #require(view.textStorage)
    let coordinator = NativeTextPane.Coordinator()
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    let mono = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
    var draft = ""
    for prefix in ["周五", "👩🏽‍💻", "A评审"] {
        draft += prefix
        NativeTextPane(text: draft, monospaced: true).apply(to: scroll, coordinator: coordinator)
        let selection = NSRange(location: 0, length: 2)
        view.setSelectedRange(selection)
        let end = storage.length
        draft += "\nreview"
        NativeTextPane(text: draft, monospaced: true).apply(to: scroll, coordinator: coordinator)
        #expect(storage.attribute(.font, at: end + 1, effectiveRange: nil) as? NSFont == mono)
        let paragraph = storage.attribute(.paragraphStyle, at: end + 1, effectiveRange: nil) as? NSParagraphStyle
        #expect(paragraph == view.defaultParagraphStyle)
        #expect(view.selectedRange() == selection)
    }
}

@MainActor
@Test(arguments: [false, true])
func appendingAModifierKeepsOnlySelectionsOfWholeCharacters(multiple: Bool) throws {
    for (last, suffix, joins) in [
        ("e", "\u{301}", true), ("👩", "🏽‍💻", true), ("🇳", "🇱", true),
        ("\r", "\nNext", true), ("ᄒ", "ᅡᆫ!", true), ("🙂", "!", false), ("🇳🇱", "🇨", false)
    ] {
        let scroll = NativeTextPane.makeScrollView()
        let view = try #require(scroll.documentView as? NSTextView)
        let input = "Keep " + last
        NativeTextPane(text: input, monospaced: false).apply(to: scroll)
        let kept = NSValue(range: NSRange(location: 0, length: 4))
        let tail = NSValue(range: NSRange(location: 5, length: last.utf16.count))
        let selected = multiple ? [kept, tail] : [tail]
        view.setSelectedRanges(selected, affinity: .upstream, stillSelecting: false)
        try #require(view.selectedRanges == selected)
        let affinity = view.selectionAffinity
        let result = input + suffix
        NativeTextPane(text: result, monospaced: false).apply(to: scroll)
        #expect(view.string.utf8.elementsEqual(result.utf8))
        #expect(view.selectionAffinity == affinity)
        if !joins {
            #expect(view.selectedRanges == selected)
        } else if multiple {
            #expect(view.selectedRanges == [kept])
        } else {
            let caret = view.selectedRange()
            #expect(caret == NSRange(location: 5, length: 0))
            let index = String.Index(utf16Offset: caret.location, in: result)
            #expect(String.Index(index, within: result) != nil)
        }
    }
}
