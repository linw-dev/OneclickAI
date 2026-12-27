import AppKit
import OneclickReview
import SwiftUI
import Testing
@testable import OneclickAI

extension DraftReviewSheet {
    // Standalone fixtures have no workbench or previous visit.
    init(input: String, result: String, monospaced: Bool, workbenchInput: String? = nil,
         useAsInput: @escaping (String) -> Void) {
        let request = ReviewProgress().begin(version: 0, input: input, result: result, monospaced: monospaced)
        self.init(request: request, workbenchInput: workbenchInput, useAsInput: useAsInput)
    }
}

/// Only the in-process host receives these key equivalents. No visible window,
/// pasteboard, accessibility permission or foreground application is needed.
@MainActor
final class ReviewHost {
    let window: NSWindow
    let host: NSView
    let review: DraftReview
    let candidate: String

    init(request: ReviewProgress.Request? = nil,
         input: String = "Send the draft at 15:00.\r\nKeep 👩🏽‍💻 Cafe\u{301}.",
         candidate: String = "Share the draft at 16:00.\r\nKeep 👩🏽‍💻 Cafe\u{301}.",
         expectedEdits: Int = 2, workbenchInput: String? = nil, disabled: Bool = false,
         isCurrent: @escaping () -> Bool = { true },
         chooseSaveLocation: @escaping ReviewSave.Choose = { _, _, _ in Issue.record("Unexpected save"); return {} },
         copyText: @escaping (String) -> Bool = { _ in Issue.record("Unexpected copy"); return false },
         useAsInput: @escaping (String) -> Void = { _ in Issue.record("Unexpected replacement") }) async throws {
        let request = request ?? ReviewProgress().begin(version: 0, input: input, result: candidate)
        self.candidate = request.result
        let comparison = try await DraftReview.compare(request.input, request.result)
        review = try #require(comparison)
        try #require(review.edits.count == expectedEdits)
        let sheet = DraftReviewSheet(request: request, workbenchInput: workbenchInput, isPresented: isCurrent,
                                     copyText: copyText, chooseSaveLocation: chooseSaveLocation,
                                     useAsInput: useAsInput)
        let area = NSRect(x: 0, y: 0, width: 752, height: 448)
        window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        host = NSHostingView(rootView: sheet.environment(\.controlActiveState, .key)
            .environment(\.accessibilityEnabled, true).disabled(disabled))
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

    func event(_ code: UInt16, _ value: String, _ flags: NSEvent.ModifierFlags,
               ignoring: String? = nil) throws -> NSEvent {
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                  windowNumber: window.windowNumber, context: nil, characters: value,
                                  charactersIgnoringModifiers: ignoring ?? value, isARepeat: false, keyCode: code)
        return try #require(key)
    }

    @discardableResult
    func send(_ code: UInt16, _ value: String, _ flags: NSEvent.ModifierFlags,
              ignoring: String? = nil) throws -> Bool {
        window.performKeyEquivalent(with: try event(code, value, flags, ignoring: ignoring))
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
@Test func queuedReplaceCannotExportTheEditorAfterReturningToReview() async throws {
    let host = try await ReviewHost()
    defer { host.close() }
    _ = try await host.reading(host.candidate)
    try #require(try host.send(14, "e", [.command, .shift]))
    try await waitForAppState { host.editors().contains { $0.isEditable } }
    let editor = try #require(host.editors().first { $0.isEditable })
    editor.insertText("手改 ", replacementRange: NSRange())
    editor.breakUndoCoalescing()
    try #require(editor.string == "手改 " + host.candidate)
    try #require(try host.send(53, "\u{1b}", []))
    // The old button can still receive a shortcut before the next layout.
    // ReviewHost reports an issue if it exports any text.
    try host.send(36, "\r", [.command, .option])
    #expect(editor.string == "手改 " + host.candidate)
    _ = try await host.reading(host.candidate)
    #expect(editor.window == nil && editor.delegate == nil)
    try #require(try host.send(14, "e", [.command, .shift]))
    try await waitForAppState { host.editors().contains { $0.isEditable } }
    let resumed = try #require(host.editors().first { $0.isEditable })
    #expect(resumed !== editor && resumed.undoManager?.canUndo == true)
    #expect(resumed.string.utf8.elementsEqual(editor.string.utf8))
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

@MainActor
@Test func reviewHistoryUsesModifiersWhenBothDirectionsAreAvailable() async throws {
    let host = try await ReviewHost()
    defer { host.close() }
    _ = try await host.reading(host.candidate)
    let one = host.review.preview(rejecting: [0]).text
    let both = host.review.preview(rejecting: [0, 1]).text
    try #require(try host.send(40, "k", .command))
    _ = try await host.reading(one)
    try #require(try host.send(125, "\u{f701}", [.command, .option, .function, .numericPad]))
    try #require(try host.send(40, "k", .command))
    _ = try await host.reading(both)
    try #require(try host.send(6, "z", .command))
    let reader = try await host.reading(one)
    try #require(host.window.makeFirstResponder(reader))
    for (typed, ignoringModifiers) in [("Z", "Z"), ("z", "Z"), ("z", "z"), ("Z", "z")] {
        try #require(try host.send(6, typed, [.command, .shift], ignoring: ignoringModifiers))
        _ = try await host.reading(both)
        try #require(try host.send(6, "z", .command))
        _ = try await host.reading(one)
        try #require(try host.send(6, "z", .command))
        _ = try await host.reading(host.candidate)
        try #require(try host.send(6, typed, [.command, .shift], ignoring: ignoringModifiers))
        _ = try await host.reading(one)
    }
    try #require(try host.send(6, "Z", [.capsLock, .command]))
    _ = try await host.reading(host.candidate)
    try #require(try host.send(6, "z", [.capsLock, .command, .shift]))
    _ = try await host.reading(one)
}

@MainActor
@Test func reviewHistoryDoesNotBorrowOtherShortcutsOrConsumeAnEmptyStack() async throws {
    let host = try await ReviewHost()
    defer { host.close() }
    _ = try await host.reading(host.candidate)
    #expect(try !host.send(6, "z", .command))
    #expect(try !host.send(6, "Z", [.command, .shift]))
    try #require(try host.send(40, "k", .command))
    _ = try await host.reading(host.review.preview(rejecting: [0]).text)
    for flags: NSEvent.ModifierFlags in [[], .control, [.command, .option], [.command, .control],
                                          [.command, .shift, .option], [.command, .function]] {
        #expect(try !host.send(6, "z", flags))
    }
    #expect(try !host.send(6, "x", .command))
    #expect(try !host.send(6, "z", [.command, .shift]))
    try #require(try host.send(6, "z", .command))
    _ = try await host.reading(host.candidate)
}

@MainActor
@Test func reviewHistoryStaysWithTheLiveReviewAndOutOfTextEditors() async throws {
    final class Current { var active = true }
    let scope = Current()
    let host = try await ReviewHost(isCurrent: { scope.active })
    defer { host.close() }
    _ = try await host.reading(host.candidate)
    try #require(try host.send(40, "k", .command))
    let one = host.review.preview(rejecting: [0]).text
    let reader = try await host.reading(one)

    let other = try await ReviewHost()
    defer { other.close() }
    _ = try await other.reading(other.candidate)
    let wrongWindow = try other.event(6, "z", .command)
    try #require(wrongWindow.window === other.window)
    #expect(!host.host.performKeyEquivalent(with: wrongWindow))

    let key = try host.event(6, "z", .command)
    let field = NSTextView(frame: NSRect(x: 0, y: 0, width: 80, height: 20))
    host.host.addSubview(field)
    try #require(host.window.makeFirstResponder(field))
    #expect(!host.host.performKeyEquivalent(with: key))
    field.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0),
                        replacementRange: NSRange(location: NSNotFound, length: 0))
    try #require(field.hasMarkedText())
    #expect(!host.host.performKeyEquivalent(with: key))
    #expect(field.hasMarkedText())
    field.unmarkText()
    try #require(host.window.makeFirstResponder(reader))
    field.removeFromSuperview()

    scope.active = false
    #expect(!host.host.performKeyEquivalent(with: key))
    scope.active = true
    try #require(try host.send(14, "e", [.command, .shift]))
    #expect(!host.host.performKeyEquivalent(with: key))
    try await waitForAppState { host.editors().contains { $0.isEditable } }
    #expect(host.editors().first { $0.isEditable }?.string == one)
    try #require(try host.send(53, "\u{1b}", []))
    _ = try await host.reading(one)
    try #require(try host.send(6, "z", .command))
    _ = try await host.reading(host.candidate)
}

@MainActor
@Test func editingRoundTripRestoresAnUndoableSnapshotAndCopiesOnlyTheVisibleOutput() async throws {
    var copies = [String]()
    let host = try await ReviewHost(copyText: { copies.append($0); return true })
    defer { host.close() }
    _ = try await host.reading(host.candidate)
    try #require(try host.send(14, "e", [.command, .shift]))
    try await waitForAppState { host.editors().contains { $0.isEditable } }
    let editor = try #require(host.editors().first { $0.isEditable })
    let suffix = " 手改👩🏽‍💻 e\u{301}\r\n"
    let draft = host.candidate + suffix
    let range = NSRange(location: host.candidate.utf16.count, length: suffix.utf16.count)
    editor.insertText(suffix, replacementRange: NSRange(location: range.location, length: 0))
    editor.breakUndoCoalescing()
    editor.setSelectedRange(range)
    let undo = try #require(editor.undoManager)

    try #require(try host.send(53, "\u{1b}", []))
    try host.send(8, "c", [.command, .shift])
    _ = try await host.reading(host.candidate)
    #expect(copies.isEmpty && editor.window == nil && editor.delegate == nil)
    try #require(try host.send(40, "k", .command))
    let mixed = host.review.preview(rejecting: [0]).text
    _ = try await host.reading(mixed)
    let actions = (host.host.accessibilityChildren() ?? []).map { $0 as AnyObject }
    let edit = try #require(actions.first { $0.accessibilityLabel?() == tr("微调成稿") })
    #expect(edit.accessibilityHelp?() == tr("恢复原勾选并继续微调，或放弃手动修改，从当前预览重新开始 (⇧⌘E)"))
    try #require(try host.send(8, "c", [.command, .shift]))
    try #require(try host.send(6, "z", .command))
    _ = try await host.reading(host.candidate)
    try #require(try host.send(14, "e", [.command, .shift]))
    try await waitForAppState {
        host.editors().contains { $0.isEditable && host.window.firstResponder === $0 }
    }
    let resumed = try #require(host.editors().first { $0.isEditable })
    let history = try #require(resumed.undoManager)
    #expect(resumed !== editor && history !== undo && resumed.textStorage !== editor.textStorage)
    #expect(!undo.canUndo && !undo.canRedo)
    editor.setSelectedRange(NSRange())
    editor.insertText("Late ", replacementRange: NSRange())
    undo.undo()
    undo.redo()
    #expect(resumed.selectedRange() == range && resumed.string.utf8.elementsEqual(draft.utf8))
    try #require(try host.send(8, "c", [.command, .shift]))
    try #require(copies.count == 2)
    #expect(copies[0].utf8.elementsEqual(mixed.utf8))
    #expect(copies[1].utf8.elementsEqual(draft.utf8))
    // Editing at the start of a resumed draft must not compress the first paragraph.
    let storage = try #require(resumed.textStorage)
    func firstLineSpacing() -> CGFloat? {
        let paragraph = storage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        return paragraph?.lineSpacing
    }
    let spacing = try #require(resumed.defaultParagraphStyle?.lineSpacing)
    #expect(firstLineSpacing() == spacing)
    // A new keystroke stays separate from the entire saved copy.
    resumed.insertText("Now ", replacementRange: NSRange())
    resumed.breakUndoCoalescing()
    #expect(firstLineSpacing() == spacing)
    history.undo()
    #expect(resumed.string.utf8.elementsEqual(draft.utf8))
    #expect(firstLineSpacing() == spacing)
    history.undo()
    #expect(resumed.string.utf8.elementsEqual(host.candidate.utf8) && !history.canUndo)
    history.redo()
    #expect(resumed.string.utf8.elementsEqual(draft.utf8))
    history.redo()
    #expect(resumed.string.utf8.elementsEqual(("Now " + draft).utf8) && !history.canRedo)
}

@MainActor
@Test func returningAndResumingInOneLayoutStillRetiresTheOldNativeEditor() async throws {
    var copies = [String]()
    let host = try await ReviewHost(copyText: { copies.append($0); return true })
    defer { host.close() }
    _ = try await host.reading(host.candidate)
    let buttons = (host.host.accessibilityChildren() ?? []).map { $0 as AnyObject }
    let reopen = try #require(buttons.first { $0.accessibilityLabel?() == tr("微调成稿") })
    try #require(try host.send(14, "e", [.command, .shift]))
    try await waitForAppState { host.editors().contains { $0.isEditable } }
    let previous = try #require(host.editors().first { $0.isEditable })
    previous.insertText("Saved ", replacementRange: NSRange())
    previous.breakUndoCoalescing()
    try #require(try host.send(53, "\u{1b}", []))
    // A retained, in-process button may still accept a press before
    // the next layout. Other AppKit versions can reject the old button.
    _ = reopen.accessibilityPerformPress?()
    try await waitForAppState {
        let fields = host.editors()
        return !fields.isEmpty && fields.allSatisfy { $0 !== previous }
    }
    if host.editors().count == 1 { try #require(try host.send(14, "e", [.command, .shift])) }
    try await waitForAppState { host.editors().contains { $0.isEditable } }
    let resumed = try #require(host.editors().first { $0.isEditable })
    previous.insertText("Late ", replacementRange: NSRange())
    #expect(previous.window == nil && resumed.undoManager?.canUndo == true)
    try #require(try host.send(8, "c", [.command, .shift]))
    #expect(copies == ["Saved " + host.candidate])
}

@MainActor
@Test func pausedEditsIgnoreLateTypingAndKeepExactBlankOrUnicodeSnapshots() async throws {
    for empty in [false, true] {
        var copies = [String]()
        let host = try await ReviewHost(copyText: { copies.append($0); return true })
        defer { host.close() }
        _ = try await host.reading(host.candidate)
        try #require(try host.send(14, "e", [.command, .shift]))
        try await waitForAppState { host.editors().contains { $0.isEditable } }
        let retired = try #require(host.editors().first { $0.isEditable })
        let saved = empty ? "" : host.candidate.precomposedStringWithCanonicalMapping
        #expect(!saved.utf8.elementsEqual(host.candidate.utf8))
        retired.insertText(saved, replacementRange: NSRange(location: 0, length: retired.string.utf16.count))
        retired.breakUndoCoalescing()
        try #require(try host.send(53, "\u{1b}", []))
        _ = try await host.reading(host.candidate)
        retired.insertText("Late", replacementRange: NSRange())
        try #require(try host.send(14, "e", [.command, .shift]))
        try await waitForAppState { host.editors().contains { $0.isEditable } }
        let current = try #require(host.editors().first { $0.isEditable })
        let history = try #require(current.undoManager)
        #expect(current !== retired && current.string.utf8.elementsEqual(saved.utf8))
        history.undo()
        #expect(current.string.utf8.elementsEqual(host.candidate.utf8))
        history.redo()
        #expect(current.string.utf8.elementsEqual(saved.utf8))
        // NSTextView updates its string immediately. The copy shortcut
        // follows SwiftUI's button state, which can update a turn later.
        func copyEnabled() -> Bool? {
            host.host.layoutSubtreeIfNeeded()
            let controls = (host.host.accessibilityChildren() ?? []).map { $0 as AnyObject }
            let button = controls.first { $0.accessibilityRole?() == .button && $0.accessibilityLabel?() == tr("复制成稿") }
            return button?.isAccessibilityEnabled?()
        }
        try await waitForAppState { copyEnabled() == !empty }
        current.insertText("Next ", replacementRange: NSRange())
        let expected = "Next " + saved
        try await waitForAppState { current.string.utf8.elementsEqual(expected.utf8) && copyEnabled() == true }
        try #require(try host.send(8, "c", [.command, .shift]))
        #expect(copies.count == 1 && copies.first?.utf8.elementsEqual(expected.utf8) == true)
    }
}

@MainActor
@Test func rapidTaskJumpsUseTheCurrentWarningBeforeTheNextLayout() async throws {
    let host = try await ReviewHost(input: "1. Read\n2. Walk", candidate: "1. Walk\n2. Read")
    defer { host.close() }
    let flags: NSEvent.ModifierFlags = [.command, .option]
    _ = try await host.reading(host.candidate)
    try #require(try host.send(40, "k", .command))
    let mixed = host.review.preview(rejecting: [0]).text
    let reader = try await host.reading(mixed)
    try #require(host.window.makeFirstResponder(reader))
    #expect(try !host.send(11, "b", flags))
    #expect(try !host.send(37, "L", [.command, .shift, .option]))
    // Jump to the missing task and back while Back still looks disabled.
    try #require(try host.send(38, "j", flags))
    try #require(try host.send(11, "b", flags))
    #expect(try !host.send(11, "b", flags))
    // The destination of the newly focused task is the first row.
    // Resolving the old row instead would change the second checkbox.
    try #require(try host.send(38, "J", [.command, .option, .capsLock]))
    try #require(try host.send(37, "¬", flags, ignoring: "l"))
    try #require(try host.send(40, "k", .command))
    _ = try await host.reading(host.candidate)
    #expect(host.window.firstResponder === reader)
    #expect(try !host.send(37, "l", flags))
    try #require(try host.send(6, "z", .command))
    _ = try await host.reading(mixed)
    #expect(try !host.send(11, "b", flags))
}

@MainActor
@Test(arguments: [
    ("1. Read\n2. Walk", "1. Walk\n2. Read", 2),
    ("09:00 Lights\n10:00 Sound\n11:00 Seating", "09:00 Seating\n10:00 Lights\n11:00 Sound", 3),
    ("09:00 灯光\n10:00 音响\n11:00 座位", "09:00 座位\n10:00 灯光\n11:00 音响", 3),
])
func taskJumpsUseWindowShortcutsOnlyWhileThePreviewNeedsThem(
    input: String, revision: String, count: Int
) async throws {
    let host = try await ReviewHost(input: input, candidate: revision, expectedEdits: count)
    defer { host.close() }
    let flags: NSEvent.ModifierFlags = [.command, .option]
    _ = try await host.reading(host.candidate)
    #expect(try !host.send(38, "j", flags))
    try #require(try host.send(40, "k", .command))
    let mixed = host.review.preview(rejecting: [0])
    let reader = try await host.reading(mixed.text)
    func waitForFocus(_ id: Int) async throws {
        try await waitForAppState {
            host.host.layoutSubtreeIfNeeded()
            let index = mixed.ranges[id].location
            return reader.layoutManager?.temporaryAttribute(.underlineStyle, atCharacterIndex: index,
                                                             effectiveRange: nil) != nil
        }
    }
    try await waitForFocus(0)
    try #require(try host.send(38, "j", flags))
    try await waitForFocus(count - 1)
    try #require(try host.send(37, "l", flags))
    try await waitForFocus(0)
    try #require(try host.send(11, "b", flags))
    try await waitForFocus(count - 1)
    try #require(try host.send(11, "b", flags))
    try await waitForFocus(0)
    #expect(reader.string == mixed.text)

    // Back twice returns to the first row. Toggling it clears both
    // conflicts, and a single undo restores the mixed decision.
    try #require(try host.send(40, "k", .command))
    _ = try await host.reading(host.candidate)
    #expect(try !host.send(38, "j", flags))
    try #require(try host.send(6, "z", .command))
    _ = try await host.reading(mixed.text)
    try #require(try host.send(14, "e", [.command, .shift]))
    try await waitForAppState { host.editors().contains { $0.isEditable } }
    #expect(try !host.send(38, "j", flags))
    #expect(try !host.send(37, "l", flags))
    #expect(try !host.send(11, "b", flags))
    try #require(try host.send(53, "\u{1b}", []))
    _ = try await host.reading(mixed.text)
    try #require(try host.send(6, "z", .command))
    _ = try await host.reading(host.candidate)
    #expect(try !host.send(38, "j", flags))
}

@MainActor
@Test func firstReviewFrameShowsTheEditAfterManyShortLines() async throws {
    let prefix = String(repeating: "\r\n", count: 300) + "Meet team "
    let middle = String(repeating: "\r\nOrientation for new attendees.", count: 90) + "\r\nMeet team "
    let host = try await ReviewHost(input: prefix + "blue." + middle + "red.",
                                    candidate: prefix + "red." + middle + "blue.")
    defer { host.close() }
    let change = try #require(host.review.preview().ranges.first)
    try #require(change.location == prefix.utf16.count && change.length > 0)
    func checkVisible(_ field: NSTextView) throws {
        // Filling the visible paragraphs can move a provisionally laid-out
        // edit. Inspect the rendered frame without forcing more layout.
        host.host.layoutSubtreeIfNeeded()
        let area = host.host.bounds
        let image = try #require(host.host.bitmapImageRepForCachingDisplay(in: area))
        host.host.cacheDisplay(in: area, to: image)
        let layout = try #require(field.layoutManager)
        let container = try #require(field.textContainer)
        let origin = field.textContainerOrigin
        let clip = field.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = layout.glyphRange(forBoundingRectWithoutAdditionalLayout: clip, in: container)
        let visible = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let role = field.accessibilityLabel() ?? "Text"
        #expect(NSLocationInRange(change.location, visible), "\(role) shows \(visible), expected \(change)")
    }

    let preview = try await host.reading(host.candidate)
    try checkVisible(preview)
    #expect(preview.selectedRange() == NSRange())
    try #require(try host.send(14, "e", [.command, .shift]))
    try await waitForAppState {
        host.editors().contains { $0.isEditable && host.window.firstResponder === $0 }
    }
    let reference = try #require(host.editors().first { !$0.isEditable })
    let editor = try #require(host.editors().first { $0.isEditable })
    try checkVisible(reference)
    try checkVisible(editor)
    #expect(editor.selectedRange() == NSRange(location: change.location, length: 0))

    // Reading elsewhere immediately after a jump takes precedence.
    editor.scroll(.zero)
    await withCheckedContinuation { turn in DispatchQueue.main.async { turn.resume() } }
    host.host.layoutSubtreeIfNeeded()
    #expect(editor.visibleRect.minY == 0)
}
