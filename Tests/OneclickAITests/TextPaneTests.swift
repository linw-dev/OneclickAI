import AppKit
import OneclickCore
import OneclickReview
import SwiftUI
import Testing
@testable import OneclickAI

@Test func jsonPositionsUseGraphemesAndSelectTheActualComma() async throws {
    for (source, expected) in [
        ("{\r\n  \"🌱\": [\"e\u{301}\", \"中文\",\r\n  ]\r\n}", ","),
        ("{\"👩🏽‍💻\":42,   }", ","),
        ("{\"é\":3 ?}", "?"),
        ("[1,2,", ""),
        ("[1,\n  truX]", "truX"),
        ("{\"组合\u{301}\" 9}", "9"),
    ] {
        do {
            _ = try TextTool.formatJSON.apply(to: source)
            Issue.record("Expected a JSON issue")
        } catch let issue as JSONIssue {
            let selected = await issue.selection(in: source)
            let range = try #require(selected)
            #expect((source as NSString).substring(with: range) == expected)
            if expected.isEmpty { #expect(range.location == source.utf16.count) }
        }
    }
}

@MainActor
@Test func jsonLocationsClearWhenTheUserEditsOrChangesTools() async throws {
    let model = WorkbenchModel()
    model.select(TextTool.formatJSON)
    model.replaceInput(with: "[1,]")
    try await waitForAppState { model.jsonIssue != nil }
    let issue = try #require(model.jsonIssue)
    let selection = await issue.selection(in: model.input)
    #expect(selection == NSRange(location: 2, length: 1))
    model.edit("[1]")
    #expect(model.jsonIssue == nil && model.issue == nil)
    model.select(TextTool.uniqueLines)
    #expect(model.jsonIssue == nil)
}

@MainActor
@Test func nativeEditorKeepsDraftSelectionAndDoesNotChangeCodePunctuation() throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    let sample = #"{"draft":"A -- B"}"#
    var update = ""
    let input = NativeTextPane(text: sample, monospaced: true, editor: editor) { update = $0 }
    input.apply(to: scroll, coordinator: coordinator)
    #expect(view.isEditable && view.allowsUndo && !view.isRichText)
    #expect(!view.isAutomaticQuoteSubstitutionEnabled && !view.isAutomaticDashSubstitutionEnabled)
    #expect(!view.isAutomaticTextReplacementEnabled && !view.isAutomaticSpellingCorrectionEnabled)
    let range = (sample as NSString).range(of: "--")
    editor.focus(selecting: range)
    #expect(view.selectedRange() == range)
    input.apply(to: scroll, coordinator: coordinator)
    #expect(view.selectedRange() == range)
    view.insertText("🌱", replacementRange: range)
    #expect(update == #"{"draft":"A 🌱 B"}"#)
    #expect(coordinator.rendered == view.string)
    NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
    #expect(coordinator.rendered == nil && coordinator.onEdit == nil)
}

@MainActor
@Test func appendingStreamTextPreservesReadingSelectionAcrossGraphemeBoundaries() throws {
    let scroll = NativeTextPane.makeScrollView()
    let coordinator = NativeTextPane.Coordinator()
    let view = try #require(scroll.documentView as? NSTextView)
    var text = String(repeating: "Sample 🌱\n", count: 3_000) + "e"
    NativeTextPane(text: text, monospaced: false).apply(to: scroll, coordinator: coordinator)
    let selection = NSRange(location: 10, length: 6)
    view.setSelectedRange(selection)
    for suffix in ["\u{301}", " 你好", "👩", "🏽", "\u{200d}💻", "\r", "\n"] {
        text += suffix
        NativeTextPane(text: text, monospaced: false).apply(to: scroll, coordinator: coordinator)
        #expect(view.string.utf8.elementsEqual(text.utf8))
        #expect(view.selectedRange() == selection)
    }
    NativeTextPane(text: "unrelated", monospaced: false).apply(to: scroll, coordinator: coordinator)
    #expect(view.string == "unrelated" && view.selectedRange() == NSRange(location: 0, length: 0))
}

@MainActor
@Test func appKitCompositionSurvivesAnUnrelatedRefreshAndUndoIsLocal() async throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    var draft = ""
    let pane = NativeTextPane(text: draft, monospaced: false, editor: editor) { draft = $0 }
    pane.apply(to: scroll, coordinator: coordinator)
    let marked = "pin"
    view.setMarkedText(marked, selectedRange: NSRange(location: 3, length: 0),
                       replacementRange: NSRange(location: 0, length: 0))
    #expect(view.hasMarkedText())
    // A deferred switch between text systems can drop the first composition.
    await withCheckedContinuation { (turn: CheckedContinuation<Void, Never>) in
        DispatchQueue.main.async { turn.resume() }
    }
    try #require(view.hasMarkedText() && view.markedRange() == NSRange(location: 0, length: 3))
    #expect(draft.isEmpty)
    pane.apply(to: scroll, coordinator: coordinator)
    #expect(view.hasMarkedText() && view.string == marked)
    view.insertText("拼", replacementRange: view.markedRange())
    #expect(!view.hasMarkedText() && draft == "拼")
    view.insertText("音", replacementRange: NSRange(location: 1, length: 0))
    view.breakUndoCoalescing()
    #expect(draft == "拼音" && coordinator.undo.canUndo)
    NativeTextPane(text: "changed", monospaced: false, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    #expect(view.string == "changed" && !coordinator.undo.canUndo)
}

@MainActor
@Test func longProviderOutputCountsCompleteCharactersOnceAtTheEnd() async throws {
    let body = String(repeating: "e\u{301} 👩🏽‍💻\n", count: 1_500)
    let transport = MockTransport([.init(200, try sse(body) + "\n\ndata: [DONE]\n", chunkSize: 4096)])
    let model = WorkbenchModel()
    model.select(WorkbenchModel.Mode.agent)
    model.run(agent: AIAgent.defaults[0], service: transport.provider(), session: transport.session)
    try await waitForAppState { !model.isRunning }
    #expect(model.issue == nil && !model.isRunning)
    #expect(model.result.utf8.elementsEqual(body.utf8))
    #expect(model.resultCount == body.count)
}

@Test func jsonSelectionIncludesTheClusterContainingACombiningError() async throws {
    let source = "\"🌱\"\u{301}X"
    do {
        _ = try TextTool.formatJSON.apply(to: source)
        Issue.record("Expected invalid JSON")
    } catch let issue as JSONIssue {
        let selected = await issue.selection(in: source)
        let range = try #require(selected)
        let expected = "\"\u{301}"
        #expect((source as NSString).substring(with: range) == expected)
        #expect(issue.utf16Offset == 4 && issue.utf8Offset == 6)
    }
}

@MainActor
@Test func removeTrailingJSONCommaIsExactUndoableAndChecksTheLiveEditor() async throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    let source = "{\r\n  \"🌱\": [1, \"e\u{301},2\",  \r\n]\n}"
    let expected = "{\r\n  \"🌱\": [1, \"e\u{301},2\"  \r\n]\n}"
    var stored = source
    NativeTextPane(text: source, monospaced: true, editor: editor) { stored = $0 }
        .apply(to: scroll, coordinator: coordinator)
    do {
        _ = try TextTool.formatJSON.apply(to: source)
        Issue.record("Expected a trailing comma")
    } catch let issue as JSONIssue {
        #expect(issue.reason == .trailingComma)
        let selection = await issue.selection(in: source)
        let range = try #require(selection)
        #expect(!editor.removeComma(at: NSRange(location: 0, length: 1), in: source))
        #expect(!editor.removeComma(at: range, in: source + "changed"))
        #expect(view.string.utf8.elementsEqual(source.utf8))
        #expect(editor.removeComma(at: range, in: source))
        #expect(view.string.utf8.elementsEqual(expected.utf8))
        #expect(stored.utf8.elementsEqual(expected.utf8))
        _ = try TextTool.formatJSON.apply(to: stored)
        #expect(coordinator.undo.canUndo)
        coordinator.undo.undo()
        #expect(view.string.utf8.elementsEqual(source.utf8))
        #expect(stored.utf8.elementsEqual(source.utf8))
        coordinator.undo.redo()
        #expect(view.string.utf8.elementsEqual(expected.utf8))
    }
    NativeTextPane.dismantleNSView(scroll, coordinator: coordinator)
}

@MainActor
@Test func nativeEditorSharesAnExactSnapshotUntilTheNextEdit() throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    coordinator.editor = editor
    editor.view = view
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    var draft = ""
    NativeTextPane(text: draft, monospaced: false, editor: editor) { draft = $0 }
        .apply(to: scroll, coordinator: coordinator)
    let input = "\u{feff}" + String(repeating: "e\u{301}\0👩🏽‍💻 文\r\né หัวข้อ\n", count: 5_000)
    view.insertText(input, replacementRange: NSRange(location: 0, length: 0))
    let prior = draft
    #expect(prior.isContiguousUTF8 && coordinator.rendered?.isContiguousUTF8 == true)
    #expect(prior.utf8.elementsEqual(input.utf8))
    view.breakUndoCoalescing()
    view.insertText("🌱", replacementRange: NSRange(location: 1, length: 2))
    #expect(prior.utf8.elementsEqual(input.utf8))
    let expected = (input as NSString).replacingCharacters(in: NSRange(location: 1, length: 2), with: "🌱")
    #expect(draft.isContiguousUTF8 && draft.utf8.elementsEqual(expected.utf8))
    let selection = view.selectedRange()
    NativeTextPane(text: draft, monospaced: false, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    #expect(view.selectedRange() == selection && coordinator.undo.canUndo)
}

@MainActor
@Test func undoOfOneCharacterInALongDocumentKeepsPreviewAndEditorInSync() async throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let text = "A🙂\n" + String(repeating: "Please send\nthe draft.\n\n", count: 1_000)
    model.replaceInput(with: text)
    let scroll = NativeTextPane.makeScrollView()
    let coordinator = NativeTextPane.Coordinator()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    model.inputEditor.view = view
    coordinator.editor = model.inputEditor
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    NativeTextPane(text: text, monospaced: false, editor: model.inputEditor, onEdit: model.edit)
        .apply(to: scroll, coordinator: coordinator)
    let change = NSRange(location: 1, length: 2)
    view.setSelectedRange(change)
    view.insertText("界", replacementRange: change)
    view.breakUndoCoalescing()
    let revised = model.input
    #expect(revised.hasPrefix("A界\n") && coordinator.undo.canUndo)
    coordinator.undo.undo()
    #expect(view.string.utf8.elementsEqual(text.utf8) && model.input.utf8.elementsEqual(text.utf8))
    try await waitForAppState { !model.isPreparing }
    #expect(try model.result == TextTool.joinLines.apply(to: text))
    coordinator.undo.redo()
    #expect(view.string.utf8.elementsEqual(revised.utf8) && model.input.utf8.elementsEqual(revised.utf8))
    try await waitForAppState { !model.isPreparing }
    #expect(try model.result == TextTool.joinLines.apply(to: revised))
}

@MainActor
@Test func largeWholeDocumentReplacementsBudgetOnlyTheirOwnRunOfEdits() throws {
    let scroll = NativeTextPane.makeScrollView()
    let coordinator = NativeTextPane.Coordinator()
    let editor = NativeTextPane.Editor()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    coordinator.editor = editor
    let undo = coordinator.undo
    undo.groupsByEvent = false
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    let line = String(repeating: "x", count: 63) + "\n"
    let document = String(repeating: line, count: 32_768)
    func replace(with text: String, in range: NSRange? = nil) {
        let target = range ?? NSRange(location: 0, length: view.textStorage?.length ?? 0)
        view.setSelectedRange(target)
        view.breakUndoCoalescing()
        undo.beginUndoGrouping()
        view.insertText(text, replacementRange: target)
        view.breakUndoCoalescing()
        undo.endUndoGrouping()
    }
    NativeTextPane(text: "0" + document, monospaced: false, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    for i in 1...10 {
        replace(with: "\(i)" + document)
        #expect(undo.levelsOfUndo == (i <= 8 ? 0 : 8))
    }
    for i in (2...9).reversed() {
        try #require(undo.canUndo)
        undo.undo()
        #expect(coordinator.rendered?.hasPrefix("\(i)x") == true)
    }
    #expect(!undo.canUndo)
    for _ in 0..<8 { undo.redo() }
    #expect(coordinator.rendered?.hasPrefix("10x") == true && !undo.canRedo)
    let small = String(repeating: line, count: 2_048)
    for _ in 0..<4 { replace(with: small) }
    #expect(undo.levelsOfUndo > 8)
    for _ in 0..<12 { replace(with: "a", in: NSRange(location: 0, length: 0)) }
    #expect(undo.levelsOfUndo == 0)
    for _ in 0..<12 { undo.undo() }
    #expect(coordinator.rendered == small && undo.canUndo)
    NativeTextPane(text: "Other", monospaced: false, editor: editor)
        .apply(to: scroll, coordinator: coordinator)
    #expect(!undo.canUndo && !undo.canRedo && undo.levelsOfUndo == 0)
}

@MainActor
@Test func reviewReplacesOneChoiceWithoutDroppingTheReadersSelection() async throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let manager = try #require(view.layoutManager)
    let coordinator = ReviewTextPane.Coordinator()
    let anchor = "👩🏽‍💻 document"
    let text = "Old \(anchor)\nA new note.\nSee you at 15:30."
    let revision = "Revised \(anchor)\nA note. 🙂\nSee you at 16:00."
    let review = try await DraftReview.compare(text, revision)
    var session = DraftReviewSession(try #require(review))
    func update() {
        ReviewTextPane(preview: session.preview, excluded: session.excluded, focus: session.focus,
                       reveal: session.reveal, monospaced: false).apply(to: scroll, coordinator: coordinator)
        #expect(view.string.utf8.elementsEqual(session.preview.text.utf8))
        for (i, range) in session.preview.ranges.enumerated() where range.length > 0 {
            let mark = manager.temporaryAttribute(.backgroundColor, atCharacterIndex: range.location,
                                                  effectiveRange: nil)
            #expect((mark == nil) == session.excluded.contains(i))
        }
    }
    update()
    view.setSelectedRange((revision as NSString).range(of: anchor))
    for i in session.review.edits.indices {
        session.choose(false, at: i)
        update()
        #expect(view.selectedRange() == (session.preview.text as NSString).range(of: anchor))
    }
    #expect(view.string == text)
    session.undo()
    update()
    session.redo()
    update()
    session.chooseAll(true)
    update()
    // A new session can have the same number of choices. Verify both
    // unchanged regions before reusing the previous document's layout.
    let other = try await DraftReview.compare("Old café today", "New café today")
    session = DraftReviewSession(try #require(other))
    session.toggleFocused()
    update()
    #expect(view.string == "Old café today")
}

@MainActor
@Test func reviewHighlightsSurviveInvalidationAndNeverLeakIntoAnotherComparison() async throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let manager = try #require(view.layoutManager)
    let coordinator = ReviewTextPane.Coordinator()
    func update(_ session: DraftReviewSession) {
        ReviewTextPane(preview: session.preview, excluded: session.excluded, focus: session.focus,
                       reveal: session.reveal, monospaced: false).apply(to: scroll, coordinator: coordinator)
        let expected = session.preview
        #expect(WorkbenchText.equal(WorkbenchText.snapshot(view.string), expected.text))
        var colors = [Bool](repeating: false, count: expected.text.utf16.count)
        var underlines = colors
        for (i, range) in expected.ranges.enumerated() {
            for j in range.location..<NSMaxRange(range) {
                colors[j] = !session.excluded.contains(i)
                underlines[j] = session.focus == i
            }
        }
        // Keep TextKit reads in this main-actor scope, including in optimized builds.
        var backgrounds = [Bool]()
        var focusMarks = [Bool]()
        for index in colors.indices {
            backgrounds.append(manager.temporaryAttribute(.backgroundColor, atCharacterIndex: index,
                                                          effectiveRange: nil) != nil)
            focusMarks.append(manager.temporaryAttribute(.underlineStyle, atCharacterIndex: index,
                                                         effectiveRange: nil) != nil)
        }
        #expect(backgrounds == colors)
        #expect(focusMarks == underlines)
    }

    // The revisions have identical bytes and identical final edit coordinates.
    // In the second review the earlier highlight belongs on a different word.
    let revision = "Send coffee at 16:00."
    let first = try await DraftReview.compare("Share coffee at 15:00.", revision)
    let second = try await DraftReview.compare("Send tea at 15:00.", revision)
    let a = DraftReviewSession(try #require(first))
    var b = DraftReviewSession(try #require(second))
    try #require(a.preview.ranges.count == 2 && b.preview.ranges.count == 2)
    try #require(a.preview.ranges[0] != b.preview.ranges[0] && a.preview.ranges[1] == b.preview.ranges[1])
    update(a)
    b.choose(false, at: 1)
    update(b)

    let pairs = [
        ("Hello 🌍 test", "Hello test."),
        ("One café, two teas.\r\n👩🏽‍💻 at 9:00.", "A cafe\u{301}, two teas.\n工作 at 16:00."),
        ("Part one.\nPart two. 🇨🇳", "Part one. 👋\nPart two."),
        ("", "Insert only"), ("Delete only", "")
    ]
    for (original, revision) in pairs {
        let review = try await DraftReview.compare(original, revision)
        var session = DraftReviewSession(try #require(review))
        update(session)
        for i in session.review.edits.indices {
            // TextKit can invalidate a portion of an unrelated temporary run.
            let length = session.preview.text.utf16.count
            if length > 1 {
                let tail = NSRange(location: length / 2, length: length - length / 2)
                manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: tail)
            }
            session.choose(false, at: i)
            update(session)
            session.undo()
            update(session)
            session.redo()
            update(session)
        }
        session.chooseAll(true)
        update(session)
    }
}

@MainActor
@Test(arguments: [false, true], [0, 14, 15])
func initialReviewLayoutKeepsTheTopInset(reference: Bool, initialShift: Int) async throws {
    let tail = String(repeating: "क्षेत्र में कार्य। ", count: 42) + "\nEnd"
    let review = try await DraftReview.compare("A\nB\n09:00 " + tail, "A\nB\n10:45 " + tail)
    let session = DraftReviewSession(try #require(review))
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let coordinator = ReviewTextPane.Coordinator()
    let excluded: Set<Int> = reference ? Set(session.review.edits.indices) : []
    ReviewTextPane(preview: session.preview, excluded: excluded, focus: session.focus,
                   reveal: 0, monospaced: false, sessionID: reference ? nil : session.id,
                   isReference: reference).apply(to: scroll, coordinator: coordinator)
    try #require(scroll.contentView.bounds.isEmpty)

    let area = NSRect(x: 0, y: 0, width: 340, height: 295)
    let window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView = scroll
    scroll.layoutSubtreeIfNeeded()
    // Preserve the natural first layout and replay the partial top inset
    // offsets seen on other macOS versions before the queued reveal.
    if initialShift != 0 {
        let y = CGFloat(initialShift)
        view.scroll(NSPoint(x: 0, y: y))
        try #require(view.visibleRect.minY == y)
    }
    await withCheckedContinuation { next in DispatchQueue.main.async { next.resume() } }
    #expect(!window.isVisible && view.visibleRect.width > 0)
    #expect(view.visibleRect.minY == 0)
    #expect(view.selectedRange() == NSRange() && view.string == session.preview.text)

    // A reader can deliberately reach the same offset after mounting.
    // Revealing an already visible time should preserve that position.
    let margin = view.textContainerInset.height
    view.scroll(NSPoint(x: 0, y: margin))
    try #require(margin > 0 && view.visibleRect.minY == margin)
    ReviewTextPane(preview: session.preview, excluded: excluded, focus: session.focus,
                   reveal: 1, monospaced: false, sessionID: reference ? nil : session.id,
                   isReference: reference).apply(to: scroll, coordinator: coordinator)
    await withCheckedContinuation { next in DispatchQueue.main.async { next.resume() } }
    #expect(view.visibleRect.minY == margin)
}

@MainActor
@Test(arguments: [false, true])
func aMeasuredReviewShowsTheLatestGapOnItsFirstFrame(reference: Bool) async throws {
    let middle = String(repeating: "Keep the project schedule and confirm the route 👩🏽‍💻 here.\n", count: 60)
    let result = try await DraftReview.compare("Before.\n" + middle + "End REMOVE", "After.\n" + middle + "End")
    var session = DraftReviewSession(try #require(result))
    try #require(session.preview.ranges.count == 2 && session.preview.ranges[1].length == 0)
    var area = NSSize(width: 635, height: 406)
    func pane() -> some View {
        ReviewTextPane(preview: session.preview, excluded: reference ? Set(session.review.edits.indices) : [],
                       focus: session.focus, reveal: session.reveal, monospaced: false,
                       sessionID: reference ? nil : session.id, isReference: reference)
            .frame(width: area.width, height: area.height)
    }
    func field(in node: NSView) -> NSTextView? {
        if let view = node as? NSTextView { return view }
        for child in node.subviews {
            if let view = field(in: child) { return view }
        }
        return nil
    }
    let host = NSHostingView(rootView: pane())
    host.sizingOptions = []
    host.frame = NSRect(x: 0, y: 0, width: 680, height: 448)
    host.layoutSubtreeIfNeeded()
    let view = try #require(field(in: host))
    #expect(view.window == nil && view.isSelectable && !view.isEditable)
    #expect(view.string.utf8.elementsEqual(session.preview.text.utf8))
    for index in [1, 0, 1] {
        session.select(index)
        host.rootView = pane()
        host.layoutSubtreeIfNeeded()
    }
    try #require(field(in: host) === view)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    let marker = try #require(view.subviews.first {
        reference ? $0.frame.size == NSSize(width: 8, height: 4) : $0.frame.width == 2 && $0.frame.height > 0
    })
    #expect(!window.isVisible && view.visibleRect.minY > 0 && view.visibleRect.intersects(marker.frame))

    // A late reveal from before the first frame must not take the reader back.
    view.scroll(.zero)
    host.rootView = pane()
    host.layoutSubtreeIfNeeded()
    await withCheckedContinuation { next in DispatchQueue.main.async { next.resume() } }
    #expect(view.visibleRect.minY == 0)

    // SwiftUI may send the new focus before resizing the pane.
    area = NSSize(width: 246, height: 133)
    session.select(1)
    host.rootView = pane()
    host.layoutSubtreeIfNeeded()
    #expect(view.enclosingScrollView?.bounds.size == area)
    let gap = session.preview.ranges[1]
    func markerFollowsTheGap() -> Bool {
        guard marker.superview === view, !marker.isHidden, view.visibleRect.intersects(marker.frame) else { return false }
        let rect = view.firstRect(forCharacterRange: gap, actualRange: nil)
        let expected = view.convert(window.convertFromScreen(rect), from: nil)
        return expected.insetBy(dx: -1, dy: 0).intersects(marker.frame)
    }
    #expect(markerFollowsTheGap())

    // Keep a visible marker in place when text wraps at the new width.
    area = NSSize(width: 594, height: 260)
    host.rootView = pane()
    host.layoutSubtreeIfNeeded()
    #expect(markerFollowsTheGap())

    // Once a reader has scrolled away, leave the viewport alone. The text
    // can reflow again before they manually return to the same gap.
    view.scroll(.zero)
    area = NSSize(width: 283, height: 176)
    host.rootView = pane()
    host.layoutSubtreeIfNeeded()
    #expect(view.visibleRect.minY == 0)
    view.scrollRangeToVisible(gap)
    host.layoutSubtreeIfNeeded()
    #expect(markerFollowsTheGap())
}

@MainActor
@Test func reviewRevealsTheLatestDeletionAfterJoiningAWindow() async throws {
    let middle = String(repeating: "Keep 👩🏽‍💻 here.\n", count: 60)
    let found = try await DraftReview.compare("Before.\n" + middle + "End REMOVE", "After.\n" + middle + "End")
    var session = DraftReviewSession(try #require(found))
    try #require(session.preview.ranges.count == 2 && session.preview.ranges[1].length == 0)
    let scroll = NativeTextPane.makeScrollView()
    scroll.frame = NSRect(x: 0, y: 0, width: 360, height: 190)
    let view = try #require(scroll.documentView as? NSTextView)
    let coordinator = ReviewTextPane.Coordinator()
    func render() {
        ReviewTextPane(preview: session.preview, excluded: session.excluded, focus: session.focus,
                       reveal: session.reveal, monospaced: false).apply(to: scroll, coordinator: coordinator)
    }
    func flush() async {
        await withCheckedContinuation { next in DispatchQueue.main.async { next.resume() } }
    }
    render()
    session.move(.next)
    render()
    await flush()
    try #require(view.window == nil)
    let window = NSWindow(contentRect: scroll.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = scroll
    defer { window.close() }
    scroll.layoutSubtreeIfNeeded()
    await flush()
    let caret = try #require(view.subviews.first { $0.frame.width == 2 && $0.frame.height > 0 })
    #expect(view.visibleRect.intersects(caret.frame) && view.visibleRect.minY > 0)
    #expect(!window.isVisible && view.string == session.preview.text)

    // Mark a missing passage in the reference pane without showing a
    // second insertion point beside the final editor.
    let reference = ReviewTextPane(preview: session.preview, excluded: Set(session.review.edits.indices),
                                   focus: session.focus, reveal: session.reveal, monospaced: false,
                                   label: tr("修订稿"), isReference: true)
    reference.apply(to: scroll, coordinator: coordinator)
    await flush()
    let mark = try #require(view.subviews.first { $0.frame.width > $0.frame.height && $0.frame.height == 4 })
    #expect(view.visibleRect.intersects(mark.frame))
    #expect(mark.hitTest(.zero) == nil)
    #expect(view.accessibilityLabel() == tr("修订稿") && view.string == session.preview.text)
    render()
    await flush()
    #expect(caret.frame.width == 2 && caret.superview === view)
    #expect(view.accessibilityLabel() == tr("采用后的文本"))

    session.move(.previous)
    render()
    await flush()
    #expect(caret.superview == nil && view.visibleRect.minY == 0)
}

@MainActor
@Test func batchReviewShiftsUntouchedSelectionsThroughUndoAndRedo() async throws {
    let anchors = ["👩🏽‍💻 工单", "Cafe\u{301}"]
    let old = "Draft £5\r\n\(anchors[0])\r\nMeet at 9:30.\n\(anchors[1])"
    let new = "Published £320\r\n\(anchors[0])\r\nMeet at 14:30.\n\(anchors[1])"
    let review = try await DraftReview.compare(old, new)
    var session = DraftReviewSession(try #require(review))
    try #require(session.marked.count >= 2)
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let coordinator = ReviewTextPane.Coordinator()
    func update() {
        ReviewTextPane(preview: session.preview, excluded: session.excluded, focus: session.focus,
                       reveal: session.reveal, monospaced: false, sessionID: session.id)
            .apply(to: scroll, coordinator: coordinator)
    }
    func selections() -> [NSValue] {
        anchors.map { NSValue(range: (session.preview.text as NSString).range(of: $0)) }
    }
    update()
    view.setSelectedRanges(selections(), affinity: .upstream, stillSelecting: false)
    try #require(view.selectedRanges == selections())
    let affinity = view.selectionAffinity
    func verify() {
        update()
        #expect(view.selectedRanges == selections())
        #expect(view.selectionAffinity == affinity)
        #expect(view.string.utf8.elementsEqual(session.preview.text.utf8))
    }
    session.keepMarked()
    verify()
    session.undo()
    verify()
    session.redo()
    verify()
    session.chooseAll(true)
    verify()
    session.chooseAll(false)
    verify()

    // A changed selection or another session must not inherit a stale range.
    view.setSelectedRange(session.preview.ranges[0])
    session.chooseAll(true)
    update()
    #expect(view.selectedRange().length == 0)
    view.setSelectedRanges(selections(), affinity: .downstream, stillSelecting: false)
    session = DraftReviewSession(try #require(review))
    session.chooseAll(false)
    update()
    #expect(view.selectedRange().length == 0)
}

@MainActor
@Test func aDifferentReviewCannotReuseASelectionEvenIfTheNewPreviewHasTheSamePrefix() async throws {
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let coordinator = ReviewTextPane.Coordinator()
    let phrase = "📔 Agenda"
    let new = "Updated \(phrase) at 10:30"
    func render(_ state: DraftReviewSession) {
        ReviewTextPane(preview: state.preview, excluded: state.excluded, focus: state.focus,
                       reveal: state.reveal, monospaced: false, sessionID: state.id)
            .apply(to: scroll, coordinator: coordinator)
    }
    for revision in [new, new + " with the team."] {
        let first = try await DraftReview.compare("Share \(phrase) at 9:00.", new)
        let next = try await DraftReview.compare("Print \(phrase) at 8:00.", revision)
        let initial = DraftReviewSession(try #require(first))
        render(initial)
        let range = (new as NSString).range(of: phrase)
        view.setSelectedRange(range)
        render(initial)
        try #require(view.selectedRange() == range)
        render(DraftReviewSession(try #require(next)))
        #expect(view.string == revision)
        #expect(view.selectedRange() == NSRange())
    }
}

@Test func jsonLocationsUseUnbrokenEditorCoordinates() throws {
    let input = String(repeating: "\r\n", count: 2015) + String(repeating: " ", count: 3013) + "?"
    do {
        _ = try TextTool.formatJSON.apply(to: input)
        Issue.record("Expected invalid JSON")
    } catch let issue as JSONIssue {
        #expect(issue.line == 2016 && issue.column == 3014)
        #expect(issue.userMessage.contains("2016"))
        #expect(issue.userMessage.contains("3014"))
    }
}
