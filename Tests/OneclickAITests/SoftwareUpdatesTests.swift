import Foundation
import Testing
@testable import OneclickAI

@MainActor
@Test func updatesDoNotInstallFromReadOnlyOrTranslocatedCopies() {
    let normal = URL(fileURLWithPath: "/Applications/OneclickAI.app")
    let moved = URL(fileURLWithPath: "/private/var/tmp/AppTranslocation/EXAMPLE/d/OneclickAI.app")
    #expect(!SoftwareUpdates.requiresMove(bundleURL: normal, readOnly: false))
    #expect(SoftwareUpdates.requiresMove(bundleURL: normal, readOnly: true))
    #expect(SoftwareUpdates.requiresMove(bundleURL: moved, readOnly: false))
}

@MainActor
@Test func updatesStayOfflineOutsideDistributionBundles() {
    let updates = SoftwareUpdates()
    updates.start()
    updates.setAutomatic(true)
    updates.check()
    #expect(updates.state == .localBuild)
    #expect(!updates.canCheck && !updates.automatic)
    #expect(updates.lastCheck == nil && updates.availableVersion == nil)
}

@Test func updatesAreDiscoverableInEitherSettingsLanguage() {
    let rows = SettingsSearchEntry.catalog(agents: [], services: [], workflows: [], applications: [])
    for term in ["检查更新", "update", "version", "软件更新"] {
        #expect(SettingsSearchEntry.matching(term, in: rows).first?.id == .general(.updates))
    }
}
