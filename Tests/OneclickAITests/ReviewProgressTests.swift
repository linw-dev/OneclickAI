import AppKit
import OneclickReview
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
struct ReviewProgressTests {
    @Test func escapeAndResumeKeepTheMeetingTimeAndFocusedChoice() async throws {
        if let language = ProcessInfo.processInfo.environment["ONECLICK_DOC_LANGUAGE"] {
            UserDefaults.standard.register(defaults: [InterfaceLanguage.preferenceKey: language])
            try #require(InterfaceLanguage.current.rawValue == language)
        }
        let drafts = DraftComparison(), progress = drafts.reviewProgress
        let english = InterfaceLanguage.current == .english
        let count = english ? 3 : 2
        var next: ReviewProgress.Request?
        let button = ReviewButton(progress: progress, comparing: true) { next = drafts.reviewDrafts() }
        let entry = NSHostingView(rootView: button.environment(\.controlActiveState, .key)
            .environment(\.accessibilityEnabled, true))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 220, height: 56),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.contentView = entry
        defer { window.contentView = nil; window.close() }
        func shows(_ title: String) -> Bool {
            entry.layoutSubtreeIfNeeded()
            return (entry.accessibilityChildren() ?? []).contains { ($0 as AnyObject).accessibilityLabel?() == title }
        }
        let start = english ? "Review edits" : "审阅改动"
        try await waitForAppState { shows(start) }
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
                                   timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                   characters: "d", charactersIgnoringModifiers: "d", isARepeat: false, keyCode: 2)
        let event = try #require(key)
        try #require(window.performKeyEquivalent(with: event))
        let first = try #require(next)
        let expected = first.result.replacingOccurrences(of: "16:00", with: "15:00")
        let host = try await ReviewHost(request: first, expectedEdits: count)
        defer { host.close() }
        _ = try await host.reading(first.result)
        #expect(!progress.canResume)
        let time = try #require(host.review.edits.first { $0.original == "15:00" })
        for _ in 0..<time.id {
            try #require(try host.send(125, "\u{f701}", [.command, .option, .function, .numericPad]))
        }
        // Esc can arrive before SwiftUI draws the newly unchecked row.
        try #require(try host.send(40, "k", .command))
        try #require(try host.send(53, "\u{1b}", []))
        first.remember(nil)
        #expect(progress.canResume && !first.isCurrent)
        try await waitForAppState { shows(english ? "Resume review" : "继续审阅") }
        try #require(window.performKeyEquivalent(with: event))
        #expect(!window.isVisible)
        let second = try #require(next)
        #expect(second.version == first.version && second.id != first.id)
        first.finish()
        var copies = [String]()
        let resumed = try await ReviewHost(request: second, expectedEdits: count,
                                           copyText: { copies.append($0); return true })
        defer { resumed.close() }
        let field = try await resumed.reading(expected)
        let offset = (expected as NSString).range(of: "15:00").location
        try #require(offset != NSNotFound)
        #expect(field.layoutManager?.temporaryAttribute(.underlineStyle, atCharacterIndex: offset,
                                                         effectiveRange: nil) != nil)
        try #require(try resumed.send(8, "c", [.command, .shift]))
        #expect(copies == [expected])
        try #require(try resumed.send(6, "z", .command))
        _ = try await resumed.reading(first.result)
        try #require(try resumed.send(6, "Z", [.command, .shift]))
        _ = try await resumed.reading(expected)
        try #require(try resumed.send(40, "k", .command))
        _ = try await resumed.reading(first.result)
        #expect(drafts.pair.original == first.input && drafts.pair.revision == first.result)
        drafts.edit("Changed", side: .original)
        try await waitForAppState { shows(start) }
        #expect(!second.isCurrent && !progress.canResume)
    }

    @Test func bookmarkRebuildsTaskWarningsAndTrailWithoutManualEdits() async throws {
        let comparison = try await DraftReview.compare("1. Read\n2. Walk", "1. Walk\n2. Read")
        let review = try #require(comparison)
        var session = DraftReviewSession(review)
        #expect(session.bookmark == nil)
        session.move(.next)
        let moved = DraftReviewSession(review, resuming: session.bookmark)
        #expect(moved.focus == 1 && !moved.canUndo && moved.excluded.isEmpty)
        session.choose(false, at: 0)
        session.chooseAll(true)
        session.undo()
        session.nextTaskWarning()
        session.locateTaskDestination(1)
        var editing = ReviewEditingSession()
        editing.open(session)
        let visit = try #require(editing.visit)
        visit.draft.edit("Only in this editor")
        editing.leave(visit, discarding: false)
        editing.request(.close, in: session)
        let question = try #require(editing.confirmation)
        try #require(editing.resolve(question, in: &session))
        editing.finish()

        var resumed = DraftReviewSession(review, resuming: session.bookmark)
        #expect(resumed.id != session.id && resumed.preview !== session.preview)
        #expect(resumed.preview.text == "1. Read\n2. Read" && resumed.excluded == [0])
        #expect(resumed.missingTasks == 1 && resumed.taskWarnings.count == 2)
        #expect(resumed.focus == 0 && resumed.canReturnFromTask)
        resumed.returnFromTask()
        #expect(resumed.focus == 1)
        resumed.returnFromTask()
        #expect(resumed.focus == 0 && !resumed.canReturnFromTask)
        #expect(resumed.canRedo && resumed.canUndo)
        resumed.redo()
        #expect(resumed.excluded.isEmpty && resumed.taskWarnings.isEmpty)
        #expect(!visit.draft.belongs(to: resumed))
        let other = try await DraftReview.compare("1", "2")
        let different = DraftReviewSession(try #require(other), resuming: session.bookmark)
        #expect(different.bookmark == nil && different.preview.text == "2")
    }

    @Test func taskShortcutsAndRedoSurviveAQuickDismissal() async throws {
        let drafts = DraftComparison()
        drafts.prepare(original: "1. Read\n2. Walk", revision: "1. Walk\n2. Read")
        let first = try #require(drafts.reviewDrafts())
        let host = try await ReviewHost(request: first)
        defer { host.close() }
        _ = try await host.reading(first.result)
        try #require(try host.send(40, "k", .command))
        _ = try await host.reading("1. Read\n2. Read")
        let flags: NSEvent.ModifierFlags = [.command, .option]
        try #require(try host.send(38, "j", flags))
        try #require(try host.send(37, "l", flags))
        try #require(try host.send(53, "\u{1b}", []))
        let second = try #require(drafts.reviewDrafts())
        let current = try await ReviewHost(request: second)
        defer { current.close() }
        _ = try await current.reading("1. Read\n2. Read")
        try #require(try current.send(11, "b", flags))
        try #require(try current.send(11, "b", flags))
        #expect(try !current.send(11, "b", flags))
        try #require(try current.send(6, "z", .command))
        try #require(try current.send(53, "\u{1b}", []))
        let third = try #require(drafts.reviewDrafts())
        let afterUndo = try await ReviewHost(request: third)
        defer { afterUndo.close() }
        _ = try await afterUndo.reading(first.result)
        try #require(try afterUndo.send(6, "Z", [.command, .shift]))
        _ = try await afterUndo.reading("1. Read\n2. Read")
    }

    @Test func reopeningTheSameVersionRetiresQueuedSaveCopyAndChoiceCommands() async throws {
        let drafts = DraftComparison(), progress = drafts.reviewProgress
        drafts.prepare(original: "Send at 15:00", revision: "Share at 16:00")
        let first = try #require(drafts.reviewDrafts())
        let folder = try ReviewCopyFolder()
        defer { folder.remove() }
        var replies = [@MainActor (ReviewSave.Choice) -> Void]()
        let host = try await ReviewHost(request: first, chooseSaveLocation: { window, _, reply in
            #expect(!window.isVisible)
            replies.append(reply)
            return {}
        })
        defer { host.close() }
        _ = try await host.reading(first.result)
        try #require(try host.send(40, "k", .command))
        _ = try await host.reading("Send at 16:00")
        try #require(try host.send(1, "s", .command))
        try #require(replies.count == 1)
        let second = try #require(drafts.reviewDrafts())
        #expect(!progress.isCurrent(first) && progress.isCurrent(second))
        replies[0](.file(folder.item("obsolete.txt")))
        try host.send(1, "s", .command)
        try host.send(8, "c", [.shift, .command])
        try host.send(36, "\r", [.option, .command])
        try host.send(40, "k", .command)
        let current = try await ReviewHost(request: second)
        defer { current.close() }
        _ = try await current.reading("Send at 16:00")
        #expect(replies.count == 1)
        #expect(try folder.names().isEmpty)
    }

    @Test func progressExpiresOnImportsEditsUndoModeChangesAndWindowClose() async throws {
        let model = WorkbenchModel(), drafts = model.comparison
        defer { model.stop() }
        let before = "Send at 15:00", after = "Share at 16:00"
        #expect(model.openOffline(.drafts(original: before, revision: after)))
        let comparison = try await DraftReview.compare(before, after)
        var session = DraftReviewSession(try #require(comparison))
        session.keepMarked()
        let changes: [() throws -> Void] = [
            { drafts.edit(before, side: .original) },
            { try drafts.importText(before, side: .original, at: drafts.version) },
            { #expect(model.openOffline(.drafts(original: before, revision: after))) },
            { drafts.swap(); drafts.undo() },
            { model.select(.local); model.select(.compare) },
            { model.stop() }
        ]
        for change in changes {
            let request = try #require(drafts.reviewDrafts())
            request.remember(session.bookmark)
            try #require(drafts.reviewProgress.canResume)
            try change()
            request.remember(session.bookmark)
            #expect(drafts.pair.original == before && drafts.pair.revision == after)
            #expect(!drafts.reviewProgress.isCurrent(request) && !drafts.reviewProgress.canResume)
            #expect(drafts.reviewProgress.bookmark == nil)
        }
    }

    @Test(arguments: [false, true])
    func pastingTheSameWholeInputClearsOnlyReviewProgress(awaitingSheet: Bool) async throws {
        let model = WorkbenchModel()
        let original = "甲Café\r\n原稿 👩🏽‍💻", input = "甲Cafe\u{301}\r\n原稿 👩🏽‍💻"
        model.edit(original)
        model.replaceInput(with: input)
        defer { model.stop() }
        try await waitForAppState { model.hasCompletedChanges }
        let first = try #require(model.reviewResult())
        let comparison = try await DraftReview.compare(first.input, first.result)
        var session = DraftReviewSession(try #require(comparison))
        session.chooseAll(false)
        first.remember(session.bookmark)
        first.finish()
        try #require(model.reviewProgress.canResume && model.canRestore)

        let scroll = NativeTextPane.makeScrollView()
        let field = try #require(scroll.documentView as? NSTextView)
        let coordinator = NativeTextPane.Coordinator()
        defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
        coordinator.editor = model.inputEditor
        model.inputEditor.view = field
        field.delegate = coordinator
        WorkbenchView(model: model).inputEditorPane.apply(to: scroll, coordinator: coordinator)
        let version = model.generation
        let firstCharacter = NSRange(location: 0, length: 1)
        field.insertText("甲", replacementRange: firstCharacter)
        #expect(model.reviewProgress.canResume && model.generation == version)
        field.setSelectedRange(firstCharacter)
        let selection = NSRange(location: NSNotFound, length: 0)
        field.setMarkedText("jia", selectedRange: NSRange(location: 3, length: 0), replacementRange: selection)
        try #require(field.hasMarkedText() && model.inputEditor.isComposing)
        #expect(model.reviewProgress.canResume && model.generation == version)
        field.insertText("甲", replacementRange: selection)
        #expect(!model.inputEditor.isComposing && model.reviewProgress.canResume && model.generation == version)
        let all = NSRange(location: 0, length: input.utf16.count)
        for unmark in [false, true] {
            field.setSelectedRange(all)
            let candidate = unmark ? input : "jia"
            field.setMarkedText(candidate, selectedRange: NSRange(location: candidate.utf16.count, length: 0),
                                replacementRange: selection)
            try #require(field.hasMarkedText() && model.reviewProgress.canResume)
            if unmark { field.unmarkText() }
            else { field.insertText(input, replacementRange: selection) }
            #expect(!model.inputEditor.isComposing && model.reviewProgress.canResume && model.generation == version)
        }
        let pending = awaitingSheet ? model.reviewResult() : nil
        if awaitingSheet { try #require(pending?.bookmark != nil) }
        field.setSelectedRange(all)
        field.insertText(input, replacementRange: selection)
        field.breakUndoCoalescing()

        #expect(!model.reviewProgress.canResume && model.canRestore && model.generation == version)
        if let pending {
            #expect(pending.isCurrent && pending.bookmark == nil)
            pending.finish()
        }
        let current = try #require(model.reviewResult())
        #expect(current.bookmark == nil && current.result.utf8.elementsEqual(first.result.utf8))
        current.finish()
        model.restoreInput()
        #expect(model.input.utf8.elementsEqual(original.utf8))
    }

    @Test func reviewingACompletedResultLeavesItsRawOutputUntouched() async throws {
        let model = WorkbenchModel()
        defer { model.stop() }
        let first = try #require(model.reviewResult())
        let comparison = try await DraftReview.compare(first.input, first.result)
        let review = try #require(comparison)
        var session = DraftReviewSession(review)
        session.chooseAll(false)
        first.remember(session.bookmark)
        let second = try #require(model.reviewResult())
        var accepted = [String]()
        let host = try await ReviewHost(request: second, expectedEdits: review.edits.count, useAsInput: { text in
            #expect(model.acceptResult(text, from: second))
            accepted.append(text)
        })
        defer { host.close() }
        _ = try await host.reading(first.input)
        #expect(model.resultForCopy() == first.result)
        #expect(!model.acceptResult("Late", from: first))
        try #require(try host.send(6, "z", .command))
        _ = try await host.reading(first.result)
        try #require(try host.send(36, "\r", [.option, .command]))
        try host.send(36, "\r", [.option, .command])
        #expect(accepted == [first.result])
        #expect(model.input == second.result && model.reviewProgress.bookmark == nil)
        #expect(!model.reviewProgress.isCurrent(second))
    }

    @Test func resumingDoesNotRerunAProviderAndANewRunClearsProgress() async throws {
        let model = WorkbenchModel()
        defer { model.stop() }
        let output = "Share this at 16:00"
        let response = try sse(output) + "\n\ndata: [DONE]\n\n"
        let mock = MockTransport([.init(200, response), .init(200, response)])
        let agent = AIAgent.defaults[0], service = mock.provider()
        model.select(.agent)
        model.edit("Send this at 15:00")
        model.run(agent: agent, service: service, session: mock.session)
        try await waitForAppState { !model.isRunning }
        let first = try #require(model.reviewResult())
        let comparison = try await DraftReview.compare(first.input, first.result)
        let review = try #require(comparison)
        var session = DraftReviewSession(review)
        session.keepMarked()
        first.remember(session.bookmark)
        first.finish()
        let resumed = try #require(model.reviewResult())
        #expect(DraftReviewSession(review, resuming: resumed.bookmark).preview.text == "Share this at 15:00")
        #expect(mock.calls.count == 1 && model.resultForCopy() == output)
        model.run(agent: agent, service: service, session: mock.session)
        #expect(!resumed.isCurrent && !model.reviewProgress.canResume)
        try await waitForAppState { !model.isRunning }
        let fresh = try #require(model.reviewResult())
        #expect(fresh.bookmark == nil && fresh.result == output && mock.calls.count == 2)
    }
}
