import AppKit
import OneclickReview
import SwiftUI
import Testing
@testable import OneclickAI

/// Only the in-process host receives these key equivalents. No visible window,
/// pasteboard, accessibility permission or foreground application is needed.
@MainActor
private final class ReviewHost {
    let window: NSWindow
    let host: NSView
    let review: DraftReview
    let candidate: String

    init() async throws {
        let input = "Send the draft at 15:00.\r\nKeep 👩🏽‍💻 Cafe\u{301}."
        let candidate = "Share the draft at 16:00.\r\nKeep 👩🏽‍💻 Cafe\u{301}."
        self.candidate = candidate
        let comparison = try await DraftReview.compare(input, candidate)
        review = try #require(comparison)
        try #require(review.edits.count == 2)
        let sheet = DraftReviewSheet(input: input, result: candidate, monospaced: false) { _ in
            Issue.record("A navigation action should never replace text")
        }
        let area = NSRect(x: 0, y: 0, width: 752, height: 448)
        window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        host = NSHostingView(rootView: sheet.environment(\.controlActiveState, .key))
        window.contentView = host
        window.setContentSize(area.size)
    }

    func close() {
        #expect(!window.isVisible)
        window.contentView = nil
        window.close()
    }

    func editors() -> [NSTextView] {
        host.layoutSubtreeIfNeeded()
        func visit(_ node: NSView) -> [NSTextView] {
            if let field = node as? NSTextView { return [field] }
            return node.subviews.flatMap { visit($0) }
        }
        return visit(host)
    }

    func reading(_ text: String) async throws -> NSTextView {
        try await waitForAppState {
            let fields = self.editors()
            return fields.count == 1 && fields[0].string.utf8.elementsEqual(text.utf8) && !fields[0].isEditable
        }
        return try #require(editors().first)
    }

    @discardableResult
    func send(_ code: UInt16, _ value: String, _ flags: NSEvent.ModifierFlags) throws -> Bool {
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                  windowNumber: window.windowNumber, context: nil, characters: value,
                                  charactersIgnoringModifiers: value, isARepeat: false, keyCode: code)
        return window.performKeyEquivalent(with: try #require(key))
    }
}

@MainActor
@Test func queuedReviewCommandsCannotChangeTheDraftWhileItsCopyOpens() async throws {
    let host = try await ReviewHost()
    defer { host.close() }
    _ = try await host.reading(host.candidate)
    try #require(try host.send(40, "k", .command))
    let kept = host.review.preview(rejecting: [0]).text
    _ = try await host.reading(kept)
    try #require(try host.send(14, "e", [.command, .shift]))
    // Before SwiftUI has replaced the old controls, a second command can
    // still reach one of them. The review must already be frozen.
    try host.send(40, "k", .command)
    try await waitForAppState { host.editors().contains { $0.isEditable } }
    let editor = try #require(host.editors().first { $0.isEditable })
    #expect(editor.string.utf8.elementsEqual(kept.utf8))
    try #require(try host.send(53, "\u{1b}", []))
    try await waitForAppState { host.editors().count == 1 }
    #expect(host.editors().first?.string.utf8.elementsEqual(kept.utf8) == true)
}

@MainActor
@Test func returningToASelectedPassageRestoresTheKeyboardTarget() async throws {
    let host = try await ReviewHost()
    defer { host.close() }
    let preview = try await host.reading(host.candidate)
    try #require(host.window.makeFirstResponder(preview))
    let range = (host.candidate as NSString).range(of: "👩🏽‍💻 Cafe\u{301}")
    preview.setSelectedRange(range)
    try #require(try host.send(14, "e", [.command, .shift]))
    try await waitForAppState {
        guard let field = host.editors().first(where: { $0.isEditable }) else { return false }
        return host.window.firstResponder === field
    }
    try #require(try host.send(53, "\u{1b}", []))
    let restored = try await host.reading(host.candidate)
    try await waitForAppState { host.window.firstResponder === restored }
    #expect(restored.selectedRange() == range)
    #expect(restored.responds(to: #selector(NSText.copy(_:))))
}
