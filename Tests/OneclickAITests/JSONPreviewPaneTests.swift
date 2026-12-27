import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test func coalescedJSONPreviewsReplaceCanonicallyEquivalentText() async throws {
    @MainActor final class Source: ObservableObject {
        @Published var result = ""
        @Published var isPreparing = false
    }
    struct Output: View {
        @ObservedObject var source: Source
        var body: some View {
            JSONPreviewPane(text: source.isPreparing ? "" : source.result, label: "Result")
                .accessibilityHidden(source.isPreparing)
                .allowsHitTesting(!source.isPreparing)
        }
    }
    func json(_ value: String) -> String {
        "[\n  " + Array(repeating: "\"\(value)-draft-note\"", count: 2_000).joined(separator: ",\n  ") + "\n]"
    }
    let first = json("Café"), second = json("Cafe\u{301}")
    try #require(first == second && !first.utf8.elementsEqual(second.utf8))
    let source = Source()
    source.result = first
    let host = NSHostingView(rootView: Output(source: source))
    host.frame = NSRect(x: 0, y: 0, width: 490, height: 320)
    func field(in node: NSView) -> NSTextView? {
        if let text = node as? NSTextView { return text }
        for child in node.subviews {
            if let text = field(in: child) { return text }
        }
        return nil
    }
    host.layoutSubtreeIfNeeded()
    let initial = try #require(field(in: host))
    try #require(initial.string.utf8.elementsEqual(first.utf8))
    try #require(first.utf16.count != second.utf16.count)

    // A complete paste can finish formatting before SwiftUI draws the pending state.
    for next in [second, first] {
        let previous = try #require(field(in: host))
        previous.setSelectedRange(NSRange(location: 5, length: 4))
        source.result = ""
        source.isPreparing = true
        source.result = next
        source.isPreparing = false
        // Keep all four assignments on one turn. The next layout call can
        // precede SwiftUI's delivery of the change on an older host.
        let length = next.utf16.count
        try await waitForAppState {
            host.layoutSubtreeIfNeeded()
            return field(in: host)?.textStorage?.length == length
        }
        let view = try #require(field(in: host))
        let sameBytes = view.string.utf8.elementsEqual(next.utf8)
        #expect(sameBytes)
        #expect(view.selectedRange() == NSRange())
    }
}

@MainActor
@Test func pendingJSONResultsLeaveTheWindowAndNeverExposeAStaleSelection() throws {
    let prefix = "{\n  \"note\": \"" + String(repeating: "提案 team e\u{301} 👩🏽‍💻 ", count: 2_500)
    let suffix = "\",\n  \"count\": 1\n}"
    let initial = prefix + "A" + suffix
    let updated = prefix + "终" + suffix
    let frame = NSRect(x: 0, y: 0, width: 540, height: 320)
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    let surface = JSONPreviewPane.Surface(frame: frame)
    window.contentView = surface
    defer {
        surface.clear()
        window.contentView = nil
        window.close()
    }
    func show(_ text: String, label: String) throws -> NSTextView {
        surface.display(text, label: label)
        surface.layoutSubtreeIfNeeded()
        let scroll = try #require(surface.subviews.first as? NSScrollView)
        let view = try #require(scroll.documentView as? NSTextView)
        let manager = try #require(view.layoutManager)
        manager.ensureLayout(forCharacterRange: NSRange(location: 0, length: 4))
        #expect(!window.isVisible && view.window === window)
        #expect(!view.isEditable && view.isSelectable && view.usesFindBar)
        #expect(view.selectedRange() == NSRange() && view.accessibilityLabel() == label)
        #expect(view.accessibilityNumberOfCharacters() == text.utf16.count)
        #expect(WorkbenchText.equal(WorkbenchText.snapshot(view.string), text))
        return view
    }
    let first = try show(initial, label: "Preview")
    surface.display("", label: "Pending")
    #expect(first.window == nil && surface.subviews.isEmpty)
    let current = try show(updated, label: "Result")
    current.setSelectedRange(NSRange(location: 2, length: 4))
    surface.display("", label: "Pending")
    #expect(current.window == nil && surface.subviews.isEmpty)
    let fresh = try show(updated, label: "Ready")
    #expect(fresh !== current)

    // A delayed selection can arrive after the old result leaves the window.
    surface.display("", label: "Pending")
    fresh.setSelectedRange(NSRange(location: 2, length: 4))
    let ready = try show(updated, label: "Ready")
    #expect(ready !== fresh)
    // The detached document may no longer match its recorded prefix.
    // Do not send the old replacement range into shortened native storage.
    surface.display("", label: "Pending")
    ready.string = "unrelated"
    let replacement = try show(initial, label: "New result")
    #expect(replacement !== ready)
    // A jump to the end can change TextKit's lazy height estimate. Even
    // after returning to the top, the next result must start with a new view.
    let manager = try #require(replacement.layoutManager)
    manager.ensureLayout(forCharacterRange: NSRange(location: 0, length: initial.utf16.count))
    replacement.scrollRangeToVisible(NSRange(location: initial.utf16.count - 1, length: 1))
    replacement.setSelectedRange(NSRange())
    replacement.scroll(.zero)
    surface.display("", label: "Pending")
    let afterJump = try show(updated, label: "Result")
    #expect(afterJump !== replacement)
    // An offscreen temporary highlight is not part of textStorage.
    let layout = try #require(afterJump.layoutManager)
    layout.addTemporaryAttribute(.backgroundColor, value: NSColor.systemYellow,
                                 forCharacterRange: NSRange(location: 12_000, length: 1))
    surface.display("", label: "Pending")
    let clear = try show(updated, label: "Result")
    #expect(clear !== afterJump)
    let clean = try #require(clear.layoutManager)
    #expect(clean.temporaryAttributes(atCharacterIndex: 12_000, effectiveRange: nil).isEmpty)
    surface.clear()
    #expect(surface.subviews.isEmpty && clear.window == nil)

    // A retired selection may have a permanent attribute at the replacement
    // point. Rebuilding its storage from plain text would lose that attribute.
    let styled = try show(initial, label: "Styled")
    let range = NSRange(location: prefix.utf16.count, length: 1)
    let tint = NSColor.systemRed
    styled.textStorage?.addAttribute(.foregroundColor, value: tint, range: range)
    styled.setSelectedRange(range)
    surface.display("", label: "Pending")
    let restyled = try show(updated, label: "Result")
    #expect(styled !== restyled && styled.window == nil && styled.accessibilitySelectedText() == "A")
    func color(_ view: NSTextView) -> NSColor? {
        view.textStorage?.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? NSColor
    }
    #expect(color(styled) == tint && color(restyled) != tint)
}

@MainActor
@Test func smallChangesInTheMiddleOfALongJSONParagraphKeepNativeLayout() throws {
    let unit = "提案 🧑🏾‍💻 簡繁體 café e\u{301} ABC "
    let half = String(repeating: unit, count: 1_024)
    let opening = "{\n  \"draft\": \""
    let closing = "\",\n  \"index\": 1\n}"
    let prefix = opening + half
    let suffix = half + closing
    let area = NSRect(x: 0, y: 0, width: 566, height: 320)
    let window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    let surface = JSONPreviewPane.Surface(frame: area)
    window.contentView = surface
    defer {
        surface.clear()
        window.contentView = nil
        window.close()
    }
    func show(_ text: String) throws -> NSTextView {
        surface.display("", label: "Pending")
        #expect(surface.subviews.isEmpty)
        surface.display(text, label: "Result")
        surface.layoutSubtreeIfNeeded()
        let scroll = try #require(surface.subviews.first as? NSScrollView)
        let view = try #require(scroll.documentView as? NSTextView)
        let manager = try #require(view.layoutManager)
        let container = try #require(view.textContainer)
        let origin = view.textContainerOrigin
        let rect = view.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        manager.ensureLayout(forBoundingRect: rect, in: container)
        #expect(!window.isVisible && view.window === window)
        #expect(view.visibleRect.origin == .zero && view.selectedRange() == NSRange())
        #expect(view.usesFindBar && view.isSelectable && !view.isEditable)
        #expect(view.accessibilityLabel() == "Result" && view.accessibilitySelectedTextRange() == NSRange())
        #expect(view.accessibilityNumberOfCharacters() == text.utf16.count)
        #expect(WorkbenchText.equal(WorkbenchText.snapshot(view.string), text))
        return view
    }

    let original = prefix + "A" + suffix
    let first = try show(original)
    let layout = try #require(first.layoutManager)
    let laid = layout.firstUnlaidCharacterIndex()
    let updated = try show(prefix + "B" + suffix)
    // Layout beyond the viewport varies by OS. A fully measured document
    // must still be rebuilt to preserve its next native scroll position.
    if laid >= original.utf16.count - 8_192 && laid < original.utf16.count {
        #expect(updated === first)
    } else {
        #expect(updated !== first)
    }
    // A selection that arrives during the debounce still belongs to
    // the detached document. It must not follow a middle replacement.
    surface.display("", label: "Pending")
    let oldRange = NSRange(location: prefix.utf16.count, length: 1)
    updated.setSelectedRange(oldRange)
    let unselected = try show(prefix + "C" + suffix)
    #expect(unselected !== updated && updated.window == nil)
    #expect(updated.selectedRange() == oldRange && updated.accessibilitySelectedText() == "B")

    // With a stable selection only the old layout may be recycled.
    // The outgoing view must retain its original text and selection.
    unselected.setSelectedRange(oldRange)
    let measured = try #require(unselected.layoutManager)
    let position = measured.firstUnlaidCharacterIndex()
    let active = try show(prefix + "D" + suffix)
    #expect(active !== unselected && active.textStorage !== unselected.textStorage)
    #expect(unselected.window == nil && unselected.accessibilitySelectedText() == "C")
    if position >= original.utf16.count - 8_192 && position < original.utf16.count {
        #expect(active.layoutManager === measured)
    }
    unselected.setSelectedRange(NSRange(location: 2, length: 3))
    unselected.string = "Late change to the retired view"
    #expect(active.selectedRange() == NSRange())
    #expect(WorkbenchText.equal(WorkbenchText.snapshot(active.string), prefix + "D" + suffix))

    // Clearing a prior selection while detached invalidates the handoff.
    active.setSelectedRange(oldRange)
    let stale = try #require(active.layoutManager)
    surface.display("", label: "Pending")
    active.setSelectedRange(NSRange())
    let restarted = try show(prefix + "E" + suffix)
    #expect(restarted !== active && restarted.layoutManager !== stale)

    let wide = String(repeating: "x", count: 129)
    let substantial = try show(prefix + wide + suffix)
    #expect(substantial !== restarted)
    // The byte ranges can split a combining sequence or span a line break.
    let acute = try show(prefix + "e\u{301}" + suffix)
    let diaeresis = try show(prefix + "e\u{308}" + suffix)
    #expect(diaeresis !== acute)
    let separated = try show(prefix + "x\u{2028}y" + suffix)
    #expect(separated !== diaeresis)
    let front = try show(opening + "!" + half + "x\u{2028}y" + suffix)
    #expect(front !== separated)
    let target = NSRange(location: front.string.utf16.count - 1, length: 1)
    front.setSelectedRange(target)
    front.scrollRangeToVisible(target)
    #expect(front.accessibilitySelectedTextRange() == target && front.visibleRect.minY > 0)
    #expect(NSLocationInRange(target.location, front.accessibilityVisibleCharacterRange()))

    // A bidirectional run can be far from both the start and the edit.
    // Keep the original selection on its view and use a fresh layout.
    let letters = String(repeating: "example ", count: 3_200)
    let mixed = opening + letters + "\u{05D0}\u{05D1}\u{05D2} " + letters
    let prior = try show(mixed + "A" + closing)
    let oldManager = try #require(prior.layoutManager)
    prior.setSelectedRange(NSRange(location: 4, length: 7))
    let changed = try show(mixed + "B" + closing)
    #expect(changed.layoutManager !== oldManager && prior.window == nil)
    #expect(prior.selectedRange() == NSRange(location: 4, length: 7))

    // A neutral edit does not make an existing RTL run safe to reuse.
    let neutral = try show(mixed + "?" + closing)
    #expect(neutral !== changed)
    neutral.setSelectedRange(NSRange(location: 4, length: 7))
    let other = try #require(neutral.layoutManager)
    let punctuation = try show(mixed + "(" + closing)
    #expect(punctuation.layoutManager !== other && neutral.window == nil)

    // A newly inserted right-to-left run can change the level of
    // distant glyphs even if the old paragraph was left-to-right.
    for insertion in ["\u{062B}\u{0650}", "\u{05D0}", "\u{0661}", "\u{2067}abc\u{2069}",
                      "\u{202B}abc\u{202C}", "\u{200F}"] {
        let left = try show(original)
        let previous = try #require(left.layoutManager)
        left.setSelectedRange(oldRange)
        let right = try show(prefix + insertion + suffix)
        #expect(right.layoutManager !== previous && left.accessibilitySelectedText() == "A")
        let plain = try show(original)
        let inserted = try show(prefix + insertion + suffix)
        #expect(plain !== inserted)
    }

    // An Arabic comma can affect a jump back to the middle. A run of
    // ideographic commas can change the wrapping at a distant line end.
    let empty = prefix + suffix
    for inserted in ["\u{060C}", String(repeating: "、", count: 42)] {
        for selected in [false, true] {
            let before = try show(empty)
            let manager = try #require(before.layoutManager)
            if selected { before.setSelectedRange(NSRange(location: 4, length: 7)) }
            let result = try show(prefix + inserted + suffix)
            #expect(result.layoutManager !== manager && before.window == nil)
        }
    }

    // Whitespace in the source can change while the formatted bytes stay
    // identical. Reuse only the layout. A late selection belongs to the
    // retired view, even with a long bidirectional paragraph.
    let identical = mixed + "é" + closing
    let stable = try show(identical)
    let stableLayout = try #require(stable.layoutManager)
    let end = stableLayout.firstUnlaidCharacterIndex()
    let same = try show(identical)
    #expect(same !== stable && stable.window == nil && same.textStorage !== stable.textStorage)
    if end >= identical.utf16.count - 8_192 && end < identical.utf16.count {
        #expect(same.layoutManager === stableLayout)
    }
    stable.setSelectedRange(NSRange(location: 4, length: 7))
    stable.string = "Late"
    #expect(same.selectedRange() == NSRange() && WorkbenchText.equal(same.string, identical))
    let staleLayout = try #require(same.layoutManager)
    surface.display("", label: "Pending")
    staleLayout.addTemporaryAttribute(.spellingState, value: 1, forCharacterRange: NSRange(location: 12_000, length: 1))
    let clean = try show(identical)
    #expect(clean.layoutManager !== staleLayout)
    let selectedLayout = try #require(clean.layoutManager)
    clean.setSelectedRange(NSRange(location: 4, length: 7))
    let cleared = try show(identical)
    #expect(cleared.layoutManager !== selectedLayout && clean.selectedRange().length == 7)
    let equivalent = try show(mixed + "e\u{301}" + closing)
    #expect(equivalent.layoutManager !== cleared.layoutManager)

    // Both the minimum prefix and the size-dependent cutoff count UTF-8 bytes.
    for (size, boundary) in [(65_536, 16_384), (163_840, 20_480)] {
        let head = opening + String(repeating: "字", count: 100)
        let before = head + String(repeating: "x", count: boundary - head.utf8.count - 1)
        let after = String(repeating: "y", count: size - boundary - 1 - closing.utf8.count) + closing
        let first = try show(before + "AA" + after)
        let second = try show(before + "BA" + after)
        #expect(first !== second)
        let layout = try #require(second.layoutManager)
        let laid = layout.firstUnlaidCharacterIndex()
        let length = second.string.utf16.count
        let third = try show(before + "BB" + after)
        if laid >= length - 8_192 && laid < length {
            #expect(second === third)
        } else {
            #expect(second !== third)
        }
    }
}

@MainActor
@Test(arguments: [310.0, 566.0])
func monospacedJSONKeepsItsSpacingAcrossSelectionAndEdits(width: Double) throws {
    let size = NSRect(x: 0, y: 0, width: width, height: 320)
    let surface = JSONPreviewPane.Surface(frame: size)
    defer { surface.clear() }
    let half = String(repeating: "周五计划，Café e\u{301} 💡 Mónica。", count: 1_024)
    let original = "{\n  \"note\": \"" + half
    let ending = half + "\",\n  \"version\": 1\n}"
    var retained: NSTextView?
    for mark in ["A", "B", "🧑🏾‍💻", "甲", "📝"] {
        let value = original + mark + ending
        surface.display("", label: "Pending")
        surface.display(value, label: "Result")
        surface.layoutSubtreeIfNeeded()
        let scroll = try #require(surface.subviews.first as? NSScrollView)
        let view = try #require(scroll.documentView as? NSTextView)
        let storage = try #require(view.textStorage)
        let manager = try #require(view.layoutManager)
        manager.ensureLayout(forCharacterRange: NSRange(location: 0, length: 32))
        let full = NSRange(location: 0, length: storage.length)
        var span = NSRange()
        let kern = storage.attribute(.kern, at: 0, longestEffectiveRange: &span, in: full) as? NSNumber
        #expect(kern?.doubleValue == 0 && span == full)
        #expect(view.selectedRange() == NSRange())
        #expect(view.string.utf8.elementsEqual(value.utf8))
        if mark == "B" {
            view.setSelectedRange(NSRange(location: original.utf16.count, length: 1))
            retained = view
        }
    }
    #expect(retained?.accessibilitySelectedText() == "B")
}
