import Foundation
import OneclickReview
import Testing
@testable import OneclickAI

@Test func movedTasksDescribeOnlyTheCheckedPreviewAndReuseTheComparison() async throws {
    let original = "Today\r\n08:15 Meet Alex\r\n10:30 Meet Jordan\r\n14:00 Meet Lee"
    let revision = "Today\r\n08:15 Meet Lee\r\n10:30 Meet Alex\r\n14:00 Meet Jordan"
    let comparison = try await DraftReview.compare(original, revision)
    let review = try #require(comparison)
    let state = DraftReviewSession(review)
    #expect(state.taskWarnings.isEmpty)
    // Querying review.taskMoves from a cancelled task would return an
    // empty array. A decision only needs the already established mapping.
    let session = await Task {
        withUnsafeCurrentTask { $0?.cancel() }
        var copy = state
        copy.choose(false, at: 0)
        return copy
    }.value
    #expect(session.taskWarnings.count == 2 && session.missingTasks == 1)
    #expect(session.taskWarnings[0]?.issue == .duplicate)
    #expect(session.taskWarnings[0]?.proposedLine == 3)
    #expect(session.taskWarnings[2]?.issue == .missing)
    #expect(session.taskWarnings[2]?.proposedLine == 2)
    #expect(session.taskWarnings[1] == nil)
    #expect(session.preview.text == "Today\r\n08:15 Meet Alex\r\n10:30 Meet Alex\r\n14:00 Meet Jordan")

    var history = session
    history.undo()
    #expect(history.taskWarnings.isEmpty && history.missingTasks == 0)
    history.redo()
    #expect(history.taskWarnings[0]?.issue == .duplicate)
    history.chooseAll(false)
    #expect(history.taskWarnings.isEmpty && history.preview.text == original)
    history.undo()
    #expect(history.taskWarnings[2]?.issue == .missing)
    history.chooseAll(true)
    #expect(history.taskWarnings.isEmpty && history.preview.text == revision)
}

@Test func taskJumpsCanReturnAcrossDistantRowsWithoutChangingUndoOrRedo() async throws {
    let alphabet = Array("abcdefghijklmnopqrstuvwxyz")
    let tasks = (0..<128).map { "Meet team \(alphabet[$0 / 26])\(alphabet[$0 % 26])" }
    func draft(_ names: [String]) -> String {
        String(repeating: "\n", count: 300)
            + names.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
    }
    let comparison = try await DraftReview.compare(draft(tasks), draft([tasks.last!] + tasks.dropLast()))
    var session = DraftReviewSession(try #require(comparison))
    session.choose(false, at: 0)
    session.choose(false, at: 1)
    session.undo()
    session.select(64)
    let preview = session.preview
    try #require(session.canUndo && session.canRedo && !session.canReturnFromTask)
    session.nextTaskWarning()
    #expect(session.focus == 127 && session.taskWarnings[127]?.proposedLine == 301)
    session.locateTaskDestination(127)
    #expect(session.focus == 0)
    session.returnFromTask()
    #expect(session.focus == 127)
    session.returnFromTask()
    #expect(session.focus == 64 && !session.canReturnFromTask)
    session.nextTaskWarning()
    session.nextTaskWarning()
    #expect(session.focus == 0 && session.canReturnFromTask)
    #expect(session.preview === preview && session.excluded == [0])
    #expect(session.canUndo && session.canRedo)
    session.redo()
    #expect(!session.canReturnFromTask && session.excluded == [0, 1])
    let reveal = session.reveal
    session.locateTaskDestination(0)
    session.returnFromTask()
    #expect(session.reveal == reveal && session.taskWarnings[0] == nil)
}

@Test func ambiguousRowsDoNotProduceTaskControlsOrChangeNavigation() async throws {
    let comparison = try await DraftReview.compare("1. Call Alex\n2. Meet Lee", "1. Call Lee\n2. Meet Alex")
    var session = DraftReviewSession(try #require(comparison))
    session.choose(false, at: 0)
    let reveal = session.reveal
    session.nextTaskWarning()
    session.locateTaskDestination(0)
    session.returnFromTask()
    #expect(session.taskWarnings.isEmpty && !session.canReturnFromTask)
    #expect(session.reveal == reveal && session.excluded == [0])
}
