import AppKit
import Combine
#if ONECLICK_UPDATES
import Sparkle
#endif

/// The installer belongs only to distribution builds. SwiftPM clients, local
/// builds, documentation renders and preview bundles never start an updater.
@MainActor
final class SoftwareUpdates: NSObject, ObservableObject {
    static let shared = SoftwareUpdates()
    static let releases = URL(string: "https://github.com/linw-dev/OneclickAI/releases")!

    enum State: Equatable {
        case localBuild, moveToApplications, failed, ready
    }

    @Published private(set) var state: State = .localBuild
    @Published private(set) var canCheck = false
    @Published private(set) var automatic = false
    @Published private(set) var lastCheck: Date?
    @Published private(set) var availableVersion: String?

    static func requiresMove(bundleURL: URL, readOnly: Bool) -> Bool {
        readOnly || bundleURL.pathComponents.contains("AppTranslocation")
    }

    #if ONECLICK_UPDATES
    private var updater: SPUUpdater?
    #endif

    func start() {
        #if ONECLICK_UPDATES
        guard updater == nil, Bundle.main.bundleIdentifier == "com.oneclickai.menubar" else { return }
        let url = Bundle.main.bundleURL
        let readOnly = try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly
        guard !Self.requiresMove(bundleURL: url, readOnly: readOnly == true) else {
            state = .moveToApplications
            return
        }
        let driver = SPUStandardUserDriver(hostBundle: .main, delegate: self)
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: nil)
        do {
            try updater.start()
            self.updater = updater
            updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
            updater.publisher(for: \.automaticallyChecksForUpdates).assign(to: &$automatic)
            updater.publisher(for: \.lastUpdateCheckDate).assign(to: &$lastCheck)
            state = .ready
        } catch {
            state = .failed
        }
        #endif
    }

    func setAutomatic(_ enabled: Bool) {
        #if ONECLICK_UPDATES
        updater?.automaticallyChecksForUpdates = enabled
        #endif
    }

    func check() {
        #if ONECLICK_UPDATES
        guard canCheck, let updater else { return }
        StatusBarController.shared.closePopover()
        NSApp.activate(ignoringOtherApps: true)
        updater.checkForUpdates()
        #endif
    }
}

#if ONECLICK_UPDATES
extension SoftwareUpdates: @preconcurrency SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    // Keep scheduled checks out of the way while the user is editing in
    // another app. A click on either reminder brings Sparkle to the front.
    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if !handleShowingUpdate { availableVersion = update.displayVersionString }
    }

    func standardUserDriverWillFinishUpdateSession() {
        availableVersion = nil
    }
}
#endif
