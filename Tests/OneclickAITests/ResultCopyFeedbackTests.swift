import Testing
@testable import OneclickAI

@Test func anotherCopyOfTheSameResultOwnsANewConfirmation() {
    var feedback = ResultCopyFeedback<Int>()
    feedback.record(3, succeeded: true)
    let first = feedback.attempt
    feedback.record(3, succeeded: true)
    let second = feedback.attempt
    #expect(second != first)
    feedback.expire(first)
    #expect(feedback.confirmed == 3)
    feedback.expire(second)
    #expect(feedback.confirmed == nil)
    feedback.record(3, succeeded: true)
    feedback.record(3, succeeded: false)
    #expect(feedback.confirmed == nil)
}

@Test func reviewCopySurvivesTheSamePendingChoiceUpdateButNotAnotherDecision() {
    var feedback = ResultCopyFeedback<Set<Int>>()
    feedback.record([1, 3], succeeded: true)
    // A keyboard shortcut can copy the new preview before SwiftUI
    // delivers onChange for the choice that produced it.
    feedback.invalidateUnlessCurrent([1, 3])
    #expect(feedback.confirmed == [1, 3])
    feedback.invalidateUnlessCurrent([1])
    feedback.invalidateUnlessCurrent([1, 3])
    #expect(feedback.confirmed == nil)
    feedback.record([], succeeded: true)
    #expect(feedback.confirmed == [])
    feedback.invalidateUnlessCurrent(nil)
    #expect(feedback.confirmed == nil)
}
