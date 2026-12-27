import Foundation
import OneclickReview

/// A sheet owns one session. Its history holds only choices and a location,
/// never prior copies of the text or the host window's undo manager.
struct DraftReviewSession {
    let id = UUID()
    let review: DraftReview
    let marked: [Int]
    let focusOffsets: [Int]
    private let taskMoves: [DraftReview.TaskMove]
    private(set) var taskWarnings = [Int: TaskWarning]()
    private(set) var missingTasks = 0
    private var taskTrail = [Int]()

    struct TaskWarning {
        let issue: DraftReview.TaskMove.Conflict
        let proposedID: Int
        let proposedLine: Int
    }

    private(set) var preview: DraftReview.Preview
    private(set) var excluded = Set<Int>()
    private(set) var focus: Int?
    private(set) var reveal = 0

    fileprivate struct Step {
        let before: Set<Int>
        let after: Set<Int>
        let focus: Int?
    }

    private var history = [Step]()
    private var position = 0

    /// Only indices survive dismissal. The window retires this bookmark
    /// whenever either draft changes, even if Undo restores the same bytes.
    struct Bookmark {
        fileprivate let count: Int
        fileprivate let excluded: Set<Int>
        fileprivate let focus: Int?
        fileprivate let taskTrail: [Int]
        fileprivate let history: [Step]
        fileprivate let position: Int
    }

    var bookmark: Bookmark? {
        guard !history.isEmpty || focus != review.edits.indices.first else { return nil }
        return Bookmark(count: review.edits.count, excluded: excluded, focus: focus,
                        taskTrail: taskTrail, history: history, position: position)
    }

    init(_ review: DraftReview, resuming bookmark: Bookmark? = nil) {
        self.review = review
        taskMoves = review.taskMoves
        marked = review.edits.compactMap { $0.details.isEmpty ? nil : $0.id }
        focusOffsets = review.edits.map(Self.focusOffset)
        let saved = bookmark.flatMap { $0.count == review.edits.count ? $0 : nil }
        excluded = saved?.excluded ?? []
        preview = review.preview(rejecting: excluded)
        focus = saved?.focus ?? review.edits.indices.first
        if let saved {
            history = saved.history
            position = saved.position
            taskTrail = saved.taskTrail
            updateTaskWarnings()
        }
    }

    /// A uniform run matches itself shifted by one complete grapheme.
    /// Check the bytes in bulk on redraws, counting CRLF as one unit.
    static func uniformSpacing(_ value: Substring) -> (unit: Character, count: Int)? {
        guard let first = value.first, first.isWhitespace else { return nil }
        let width = first.utf8.count
        var slice = value
        return slice.withUTF8 { bytes in
            if bytes.count == width { return (first, 1) }
            guard bytes.count.isMultiple(of: width), let start = bytes.baseAddress,
                  memcmp(start, start.advanced(by: width), bytes.count - width) == 0 else { return nil }
            return (first, bytes.count / width)
        }
    }

    /// A URL or identifier can be one change even when only its tail differs.
    /// Locate the first distinct grapheme once, in the UTF-16 units TextKit uses.
    /// Uniform spacing uses counts. Mixed whitespace needs a shorter excerpt
    /// since a single mark such as ⟨NBSP⟩ can take up several columns.
    static func focusOffset(_ edit: DraftReview.Edit) -> Int {
        let a = edit.original, b = edit.proposed
        let spacing = a.first?.isWhitespace == true
        guard max(a.utf8.count, b.utf8.count) > (spacing ? 4 : 32) else { return 0 }
        if spacing, uniformSpacing(a) != nil, uniformSpacing(b) != nil { return 0 }
        var i = a.startIndex, j = b.startIndex
        var shared = 0
        while i < a.endIndex, j < b.endIndex, a[i].utf8.elementsEqual(b[j].utf8) {
            a.formIndex(after: &i)
            b.formIndex(after: &j)
            shared += 1
        }
        return shared >= (spacing ? 4 : 12) ? a[..<i].utf16.count : 0
    }

    var canUndo: Bool { position > 0 }
    var canRedo: Bool { position < history.count }
    var canGoBack: Bool { (focus ?? 0) > 0 }
    var canGoForward: Bool { (focus ?? 0) + 1 < review.edits.count }
    var canKeepMarked: Bool { marked.contains { !excluded.contains($0) } }

    enum Direction { case previous, next }

    mutating func move(_ direction: Direction) {
        guard let focus else { return }
        select(direction == .next ? focus + 1 : focus - 1)
    }

    mutating func nextMarked() {
        guard let first = marked.first else { return }
        let current = focus ?? -1
        select(marked.first { $0 > current } ?? first)
    }

    /// A grouped change is always accepted or kept in full, including words
    /// around a number. Preserve unrelated choices and undo this as one step.
    mutating func keepMarked() {
        guard let first = marked.first(where: { !excluded.contains($0) }) else { return }
        record(excluded.union(marked), at: first)
    }

    mutating func toggleFocused() {
        guard let focus else { return }
        choose(excluded.contains(focus), at: focus)
    }

    mutating func select(_ id: Int) {
        guard review.edits.indices.contains(id) else { return }
        taskTrail.removeAll()
        jump(to: id)
    }

    // A task can move between distant rows. Visiting either end only
    // changes the reading location, never the preview or the undo stack.
    var canReturnFromTask: Bool { !taskTrail.isEmpty }

    mutating func nextTaskWarning() {
        guard let first = taskMoves.first(where: { taskWarnings[$0.originalID] != nil }) else { return }
        let current = focus ?? -1
        let next = taskMoves.first { $0.originalID > current && taskWarnings[$0.originalID] != nil }
        jump(to: (next ?? first).originalID, from: focus)
    }

    mutating func locateTaskDestination(_ originalID: Int) {
        guard let warning = taskWarnings[originalID] else { return }
        jump(to: warning.proposedID, from: originalID)
    }

    mutating func returnFromTask() {
        guard let previous = taskTrail.popLast() else { return }
        jump(to: previous)
    }

    private mutating func jump(to id: Int, from previous: Int? = nil) {
        if let previous, previous != id {
            taskTrail.append(previous)
            if taskTrail.count > DraftReview.groupLimit { taskTrail.removeFirst() }
        }
        focus = id
        // Clicking the current row should also reveal it after manual scrolling.
        reveal += 1
    }

    mutating func choose(_ use: Bool, at id: Int) {
        guard review.edits.indices.contains(id) else { return }
        var choices = excluded
        if use { choices.remove(id) } else { choices.insert(id) }
        record(choices, at: id)
    }

    mutating func chooseAll(_ use: Bool) {
        record(use ? [] : Set(review.edits.indices), at: focus)
    }

    /// Returning to the decisions behind a saved copy is one undoable choice.
    mutating func restoreChoices(_ choices: Set<Int>) {
        guard choices.isSubset(of: review.edits.indices) else { return }
        record(choices, at: focus)
    }

    mutating func undo() {
        guard canUndo else { return }
        position -= 1
        let step = history[position]
        focus = step.focus
        apply(step.before)
    }

    mutating func redo() {
        guard canRedo else { return }
        let step = history[position]
        position += 1
        focus = step.focus
        apply(step.after)
    }

    private mutating func record(_ choices: Set<Int>, at id: Int?) {
        guard choices != excluded else { return }
        focus = id
        if canRedo { history.removeSubrange(position...) }
        history.append(Step(before: excluded, after: choices, focus: focus))
        if history.count > DraftReview.groupLimit { history.removeFirst() }
        position = history.count
        apply(choices)
    }

    private mutating func apply(_ choices: Set<Int>) {
        excluded = choices
        preview = review.preview(rejecting: choices)
        taskTrail.removeAll()
        updateTaskWarnings()
        reveal += 1
    }

    private mutating func updateTaskWarnings() {
        taskWarnings.removeAll(keepingCapacity: true)
        missingTasks = 0
        if !excluded.isEmpty, excluded.count < review.edits.count {
            for move in taskMoves {
                guard let issue = move.conflict(rejecting: excluded) else { continue }
                if issue == .missing { missingTasks += 1 }
                taskWarnings[move.originalID] = TaskWarning(
                    issue: issue, proposedID: move.proposedID, proposedLine: review.edits[move.proposedID].line
                )
            }
        }
    }
}
