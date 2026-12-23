import Foundation
import Testing

/// The deadline only diagnoses a stalled test. Wait for the actual UI state
/// or intercepted request, and report the original call site on failure.
@MainActor
func waitForAppState(
    sourceLocation: SourceLocation = #_sourceLocation,
    _ condition: () -> Bool
) async throws {
    let deadline = ContinuousClock.now + .seconds(10)
    while !condition() && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(condition(), "Timed out waiting for a state transition", sourceLocation: sourceLocation)
}
