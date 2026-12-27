import AppKit
import OneclickReview
import SwiftUI

/// Two independent, window-scoped editors. Neither a provider nor the local
/// pipeline can read them. Only "Use as input" exports an accepted review.
@MainActor
final class DraftComparison: ObservableObject {
    enum Side {
        case original, revision
        var opposite: Self { self == .original ? .revision : .original }
    }
    enum Status { case missing, oversized, identical, ready }

    struct Pair {
        var original: String
        var revision: String
        var samples = Set<Side>()
        // Remember only samples that this editor can bring back with native
        // undo. An imported document that happens to match a demo is user text.
        var editedSamples = [Side: String]()
        var isSample: Bool { samples.count == 2 }

        static var sample: Self {
            Self(
                original: tr("请在周五的设计评审前，把原型发送给团队。\n\n会议定在 15:00，地点在一楼会议室。"),
                revision: tr("请在周五的设计评审前，把原型分享给团队。\n\n会议定在 16:00，地点在一楼会议室。"),
                samples: [.original, .revision]
            )
        }

        subscript(_ side: Side) -> String {
            get { side == .original ? original : revision }
            set {
                samples.remove(side)
                editedSamples.removeValue(forKey: side)
                if side == .original { original = newValue } else { revision = newValue }
            }
        }

        var status: Status {
            if !DraftReview.supported(original, revision) { return .oversized }
            if original.isEmpty || revision.isEmpty { return .missing }
            return WorkbenchText.equal(original, revision) ? .identical : .ready
        }
    }

    let originalEditor = NativeTextPane.Editor()
    let revisionEditor = NativeTextPane.Editor()
    let reviewProgress = ReviewProgress()

    // Publish one change per native edit. The version also covers explicit
    // imports that change no bytes but still supersede an open review.
    private(set) var pair = Pair.sample {
        willSet { invalidateReview() }
    }
    @Published private(set) var readingFile: Side?
    @Published private(set) var version = 0

    // A review can begin after a picker closes but before its read task runs.
    // Retain only the latest presentation ID. Finishing a review must neither
    // revive an older picker nor block the next one.
    struct FileVersion: Equatable, Sendable {
        fileprivate let pair: Int
        fileprivate let review: UUID?
    }
    private var latestReview: UUID?
    var fileVersion: FileVersion { FileVersion(pair: version, review: latestReview) }
    func hasReviewed(since picked: FileVersion) -> Bool { picked.review != latestReview }

    private var previous: (before: Pair, after: Pair)?
    private var started = false
    var canUndo: Bool {
        guard let previous else { return false }
        return WorkbenchText.equal(pair.original, previous.after.original)
            && WorkbenchText.equal(pair.revision, previous.after.revision)
    }

    /// An old sheet cannot commit after switching away and back, even
    /// when the same two editors still contain byte-identical text.
    func invalidateReview() {
        version += 1
        reviewProgress.invalidate()
    }

    func reviewDrafts() -> ReviewProgress.Request? {
        guard pair.status == .ready, readingFile == nil else { return nil }
        let request = reviewProgress.begin(version: version, input: pair.original, result: pair.revision)
        latestReview = request.id
        return request
    }

    /// Seed the first visit only. Returning to Compare never discards edits.
    func prepare(original: String, revision: String) {
        guard !started else { return }
        started = true
        if !original.isEmpty || !revision.isEmpty {
            pair = Pair(original: original, revision: revision)
        }
    }

    func edit(_ text: String, side: Side, replacingAll: Bool = false) {
        // Selecting all and pasting the same text is still an explicit import.
        guard (replacingAll && pair.samples.contains(side)) || !WorkbenchText.equal(pair[side], text) else {
            // A native edit can change undo history without changing any bytes.
            invalidateReview()
            return
        }
        // Replacing an entire example (including ⌘A, ⌘V) starts a fresh pair.
        // A smaller edit keeps the other example visibly labelled.
        let origin = pair.samples.contains(side) ? pair[side] : pair.editedSamples[side]
        var value = replacingAll && pair.isSample ? Pair(original: "", revision: "") : pair
        value[side] = text
        if let origin {
            if WorkbenchText.equal(text, origin) {
                let editor = side == .original ? originalEditor : revisionEditor
                let undo = editor.view?.undoManager
                if undo?.isUndoing == true || undo?.isRedoing == true { value.samples.insert(side) }
            } else {
                value.editedSamples[side] = origin
            }
        }
        // Native undo can return to the exact state after a command.
        // Keep its single checkpoint, but hide it while either draft differs.
        started = true
        pair = value
    }

    @discardableResult
    func paste(from board: NSPasteboard, side: Side) -> Bool {
        let expectedVersion = version
        guard let text = board.string(forType: .string), !text.isEmpty else { return false }
        return (try? importText(text, side: side, at: expectedVersion)) != nil
    }

    /// A picker or a file provider may take time. Even a swap followed by
    /// undo must invalidate the operation that started on the older pair.
    func openFile(
        _ url: URL, side: Side, at picked: FileVersion,
        read: (URL) async throws -> String = DraftFile.read
    ) async throws {
        try Task.checkCancellation()
        // The newer review owns the UI even if the text also changed.
        guard !hasReviewed(since: picked) else { throw CancellationError() }
        guard readingFile == nil else { throw DraftFile.Failure.changed }
        try checkImport(at: picked.pair)
        readingFile = side
        defer { readingFile = nil }
        let text = try await read(url)
        try Task.checkCancellation()
        try importText(text, side: side, at: picked.pair)
    }

    private func checkImport(at expectedVersion: Int) throws {
        guard version == expectedVersion else { throw DraftFile.Failure.changed }
        guard !originalEditor.isComposing, !revisionEditor.isComposing else { throw DraftFile.Failure.composing }
    }

    func importText(_ text: String, side: Side, at expectedVersion: Int) throws {
        try checkImport(at: expectedVersion)
        guard !text.isEmpty else { throw DraftFile.Failure.empty }
        var value = pair.isSample ? Pair(original: "", revision: "") : pair
        value[side] = WorkbenchText.snapshot(text)
        replace(with: value)
    }

    func swap() {
        replace(with: Pair(original: pair.revision, revision: pair.original,
                           samples: Set(pair.samples.map(\.opposite))))
    }
    func clear() { replace(with: Pair(original: "", revision: "")) }
    func loadSample() { replace(with: .sample) }

    func undo() {
        guard let previous, canUndo else { return }
        self.previous = nil
        pair = previous.before
    }

    func replace(with value: Pair) {
        let changed = !WorkbenchText.equal(pair.original, value.original)
            || !WorkbenchText.equal(pair.revision, value.revision)
        guard changed || pair.samples != value.samples else {
            // Reimporting one or both drafts supersedes a pending review
            // or file read without spending the previous undo point.
            invalidateReview()
            return
        }
        started = true
        previous = (pair, value)
        pair = value
        // A queued keystroke or IME commit must edit the incoming pair, even
        // when the file callback returns before SwiftUI updates the editors.
        if changed {
            let window = originalEditor.view?.window ?? revisionEditor.view?.window
            window?.contentView?.layoutSubtreeIfNeeded()
        }
    }
}
