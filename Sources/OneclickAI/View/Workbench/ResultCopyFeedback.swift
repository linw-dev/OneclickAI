import SwiftUI

/// Track the copied result by its generation or review choices, never by
/// retaining the user's text. Recopying the same result restarts its timer.
struct ResultCopyFeedback<Revision: Equatable> {
    private(set) var attempt = 0
    private(set) var confirmed: Revision?

    mutating func record(_ revision: Revision, succeeded: Bool) {
        attempt &+= 1
        confirmed = succeeded ? revision : nil
    }

    mutating func invalidateUnlessCurrent(_ revision: Revision?) {
        if confirmed != revision { confirmed = nil }
    }

    mutating func expire(_ attempt: Int) {
        if self.attempt == attempt { confirmed = nil }
    }
}

extension View {
    func resultCopyFeedback<Revision>(
        _ feedback: Binding<ResultCopyFeedback<Revision>>, revision: Revision?
    ) -> some View {
        let attempt = feedback.wrappedValue.attempt
        return onChange(of: revision) { current in
            if feedback.wrappedValue.confirmed != nil {
                feedback.wrappedValue.invalidateUnlessCurrent(current)
            }
        }
        .task(id: attempt) {
            guard feedback.wrappedValue.confirmed != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { feedback.wrappedValue.expire(attempt) }
        }
    }
}
