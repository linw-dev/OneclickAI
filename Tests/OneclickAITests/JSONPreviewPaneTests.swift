import AppKit
import Testing
@testable import OneclickAI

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
}
