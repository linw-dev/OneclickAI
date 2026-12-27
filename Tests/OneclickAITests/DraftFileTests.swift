import AppKit
import OneclickReview
import Testing
@testable import OneclickAI

private func fixtureDirectory() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    return folder
}

@MainActor
@Test func draftFilesRoundTripExactUTF8WithIndependentSidesAndUndo() async throws {
    let folder = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("例子 1.md")
    let model = WorkbenchModel()
    model.select(.compare)
    let drafts = model.comparison
    let original = "\u{FEFF}Cafe\u{301}\r\nFriday 15:00 🗓\u{2028}尾\r"
    let revision = String(repeating: "🌿", count: DraftReview.byteLimit / 4)
    try Data(original.utf8).write(to: url)
    try await drafts.openFile(url, side: .original, at: drafts.fileVersion)
    #expect(drafts.pair.original.utf8.elementsEqual(original.utf8))
    #expect(drafts.pair.revision.isEmpty && drafts.pair.samples.isEmpty)
    #expect(drafts.readingFile == nil && drafts.canUndo)
    let other = folder.appendingPathComponent("revision.txt")
    try Data(revision.utf8).write(to: other)
    try await drafts.openFile(other, side: .revision, at: drafts.fileVersion)
    #expect(drafts.pair.revision.utf8.elementsEqual(revision.utf8))
    #expect(drafts.pair.status == .ready)
    try await drafts.openFile(other, side: .revision, at: drafts.fileVersion)
    drafts.undo()
    #expect(drafts.pair.original.utf8.elementsEqual(original.utf8))
    #expect(drafts.pair.revision.isEmpty && !drafts.canUndo)
    drafts.edit("changed", side: .original)
    #expect(try Data(contentsOf: url) == Data(original.utf8))
    #expect(try Data(contentsOf: other) == Data(revision.utf8))
    #expect(model.showingExample && !model.isRunning)
    model.stop()
}

@MainActor
@Test func unreadableEmptyBinaryAndOversizedFilesLeaveBothDraftsAlone() async throws {
    let folder = try fixtureDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let drafts = DraftComparison()
    drafts.prepare(original: "my draft", revision: "pending")
    let url = folder.appendingPathComponent("example.txt")
    let version = drafts.fileVersion
    for invalid in [folder, url, URL(string: "https://example.invalid/test.txt")!] {
        await #expect(throws: DraftFile.Failure.unreadable) {
            try await drafts.openFile(invalid, side: .revision, at: version)
        }
    }
    let cases: [(Data, DraftFile.Failure)] = [
        (Data(), .empty), (Data([0xff, 0xfe]), .invalidText),
        (Data([65, 0, 66, 0]), .invalidText), (Data([0x41, 0xef, 0xbf]), .invalidText),
        (Data(repeating: 97, count: DraftReview.byteLimit + 1), .oversized)
    ]
    for (data, reason) in cases {
        try data.write(to: url)
        await #expect(throws: reason) {
            try await drafts.openFile(url, side: .original, at: version)
        }
        #expect(drafts.fileVersion == version && !drafts.canUndo)
        #expect(drafts.readingFile == nil)
        #expect(drafts.pair.original == "my draft" && drafts.pair.revision == "pending")
        #expect(!reason.message.contains(url.lastPathComponent))
    }
}

@MainActor
@Test func aNewReviewCancelsOnlyEarlierFilePickers() async throws {
    let drafts = DraftComparison()
    drafts.prepare(original: "First", revision: "Second")
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("unused")
    let picked = drafts.fileVersion
    let review = try #require(drafts.reviewDrafts())
    for active in [true, false] {
        if !active { review.finish() }
        await #expect(throws: CancellationError.self) {
            try await drafts.openFile(url, side: .original, at: picked) { _ in
                Issue.record("A superseded picker must not start a read")
                return "Earlier file"
            }
        }
        #expect(review.isCurrent == active && review.version == drafts.version)
        #expect(drafts.readingFile == nil && drafts.pair.original == "First" && !drafts.canUndo)
    }

    // Closing the same review permits a new file, even without a text edit.
    try await drafts.openFile(url, side: .original, at: drafts.fileVersion) { _ in
        await MainActor.run { #expect(drafts.reviewDrafts() == nil) }
        return "New file"
    }
    #expect(drafts.pair.original == "New file" && drafts.pair.revision == "Second")
    drafts.undo()
    #expect(drafts.pair.original == "First" && drafts.pair.revision == "Second")

    let next = drafts.fileVersion
    drafts.edit("Third", side: .revision)
    #expect(!drafts.hasReviewed(since: next))
    let latest = try #require(drafts.reviewDrafts())
    #expect(drafts.hasReviewed(since: next))
    await #expect(throws: CancellationError.self) {
        try await drafts.openFile(url, side: .revision, at: next) { _ in
            Issue.record("A changed pair with a new review must cancel without an alert")
            return "Earlier revision"
        }
    }
    #expect(latest.isCurrent && drafts.pair.revision == "Third")
}

@MainActor
@Test func delayedFileCannotReplaceAnEditedRestoredOrCancelledDraft() async throws {
    let model = WorkbenchModel()
    model.select(.compare)
    let drafts = model.comparison
    drafts.replace(with: .init(original: "A", revision: "B"))
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("unused")
    let version = drafts.fileVersion
    await #expect(throws: DraftFile.Failure.changed) {
        try await drafts.openFile(url, side: .original, at: version) { _ in
            await MainActor.run {
                #expect(drafts.readingFile == .original)
                #expect(!SettingsWindowController.canNavigate(hasSheet: false, leaving: model))
                #expect(!model.openOffline(.tool(.formatJSON)))
                #expect(!model.openOffline(.drafts(original: "X", revision: "Y")))
                #expect(!model.receiveSelection("Late selection"))
                #expect(model.mode == .compare && drafts.fileVersion == version && model.showingExample)
                drafts.swap()
                drafts.undo()
            }
            return "late"
        }
    }
    #expect(drafts.readingFile == nil && drafts.pair.original == "A" && drafts.pair.revision == "B")
    await #expect(throws: DraftFile.Failure.changed) {
        try await drafts.openFile(url, side: .revision, at: version) { _ in
            Issue.record("An obsolete picker must not start a read")
            return "old"
        }
    }
    await #expect(throws: DraftFile.Failure.changed) {
        try await drafts.openFile(url, side: .revision, at: drafts.fileVersion) { _ in
            await MainActor.run { model.select(.agent) }
            return "late"
        }
    }
    model.select(.compare)
    let cancelled = Task { @MainActor in
        try await drafts.openFile(url, side: .revision, at: drafts.fileVersion) { _ in
            withUnsafeCurrentTask { $0?.cancel() }
            return "cancelled"
        }
    }
    await #expect(throws: CancellationError.self) { try await cancelled.value }
    #expect(drafts.readingFile == nil && drafts.pair.original == "A" && drafts.pair.revision == "B")
    model.stop()
}

@MainActor
@Test func fileSelectionLeavesInputMethodMarkedTextInEitherEditor() throws {
    let drafts = DraftComparison()
    let editor = drafts.originalEditor
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let coordinator = NativeTextPane.Coordinator()
    editor.view = view
    coordinator.editor = editor
    view.delegate = coordinator
    NativeTextPane(text: "abc", monospaced: false, editor: editor).apply(to: scroll, coordinator: coordinator)
    defer { NativeTextPane.dismantleNSView(scroll, coordinator: coordinator) }
    let version = drafts.version
    view.setMarkedText("pin", selectedRange: NSRange(location: 3, length: 0),
                       replacementRange: NSRange(location: 3, length: 0))
    // Exercise the exact moment a file read returns. An unattached AppKit
    // editor can end its composition on the next turn of the main run loop.
    for side in [DraftComparison.Side.original, .revision] {
        #expect(throws: DraftFile.Failure.composing) {
            try drafts.importText("late", side: side, at: version)
        }
        #expect(drafts.pair.isSample)
        #expect(view.hasMarkedText())
        #expect(view.string == "abcpin")
    }
}
