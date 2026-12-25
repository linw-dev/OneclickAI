import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test func copyConfirmationKeepsTheButtonInPlaceAndAnnouncesOnlyTheVisibleLabel() throws {
    for font in [Font.body, .callout] {
        func measure(_ copied: Bool) throws -> CGSize {
            let button = Button {} label: { ResultCopyLabel(copied: copied) }
                .buttonStyle(.borderedProminent)
                .font(font)
                .environment(\.accessibilityEnabled, true)
            let host = NSHostingView(rootView: button)
            host.frame.size = host.fittingSize
            host.layoutSubtreeIfNeeded()
            let children = (host.accessibilityChildren() ?? []).map { $0 as AnyObject }
            let buttons = children.filter { $0.accessibilityRole?() == .button }
            #expect(buttons.count == 1)
            let control = try #require(buttons.first)
            let title: String? = control.accessibilityLabel?()
            #expect(title == (copied ? tr("已复制") : tr("复制结果")))
            return host.frame.size
        }
        let normal = try measure(false)
        let confirmed = try measure(true)
        #expect(normal.width > 0 && normal.height > 0)
        #expect(normal == confirmed)
    }
}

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
