/// A sheet owns one session. Its history holds only choices and a location,
/// never prior copies of the text or the host window's undo manager.
struct DraftReviewSession {
    let review: DraftReview
    private(set) var preview: DraftReview.Preview
    private(set) var excluded = Set<Int>()
    private(set) var focus: Int?
    private(set) var reveal = 0

    private struct Step {
        let before: Set<Int>
        let after: Set<Int>
        let focus: Int?
    }

    private var history = [Step]()
    private var position = 0

    init(_ review: DraftReview) {
        self.review = review
        preview = review.preview(rejecting: [])
        focus = review.edits.indices.first
    }

    var canUndo: Bool { position > 0 }
    var canRedo: Bool { position < history.count }
    var canGoBack: Bool { (focus ?? 0) > 0 }
    var canGoForward: Bool { (focus ?? 0) + 1 < review.edits.count }

    enum Direction { case previous, next }

    mutating func move(_ direction: Direction) {
        guard let focus else { return }
        select(direction == .next ? focus + 1 : focus - 1)
    }

    mutating func toggleFocused() {
        guard let focus else { return }
        choose(excluded.contains(focus), at: focus)
    }

    mutating func select(_ id: Int) {
        guard review.edits.indices.contains(id) else { return }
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
        reveal += 1
    }
}
