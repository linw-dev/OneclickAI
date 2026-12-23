import AppKit
import Foundation

enum FrontmostApplication {
    static func current(excludingSelf: Bool = false) -> FrontmostApplicationInfo? {
        guard let application = NSWorkspace.shared.frontmostApplication else {
            return nil
        }
        if excludingSelf, application.bundleIdentifier == Bundle.main.bundleIdentifier {
            return nil
        }
        return .init(
            displayName: application.localizedName ?? application.bundleIdentifier ?? "Unknown App",
            bundleIdentifier: application.bundleIdentifier ?? "unknown.bundle.identifier",
            processIdentifier: application.processIdentifier
        )
    }

    static func isCurrent(_ application: FrontmostApplicationInfo) -> Bool {
        guard let current = current() else { return false }
        return current.processIdentifier == application.processIdentifier &&
            current.bundleIdentifier == application.bundleIdentifier
    }

    /// Restore focus only from our own UI. Never take it back from a different editor.
    @MainActor
    static func ensureActive(_ application: FrontmostApplicationInfo) async -> Bool {
        if isCurrent(application) { return true }
        guard current()?.processIdentifier == ProcessInfo.processInfo.processIdentifier,
              let target = application.runningApplication, !target.isTerminated,
              target.bundleIdentifier == application.bundleIdentifier,
              target.activate(options: [.activateIgnoringOtherApps]) else { return false }
        let deadline = ContinuousClock.now + .milliseconds(300)
        while !isCurrent(application) {
            guard ContinuousClock.now < deadline, current(excludingSelf: true) == nil else { return false }
            do { try await Task.sleep(for: .milliseconds(10)) } catch { return false }
        }
        return true
    }
}
