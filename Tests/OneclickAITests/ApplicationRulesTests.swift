import Foundation
import Testing
@testable import OneclickAI

@MainActor
@Test func applicationRulesStartAndStayEmptyUntilExplicitlyAdded() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let apps = ManagedApplicationsStore(store: fixture.store)
    #expect(apps.managedApplications.isEmpty)
    let editor = KnownApplicationPreset(displayName: "Editor", bundleIdentifier: "org.example.editor")
    apps.add(editor)
    apps.add(editor)
    #expect(ManagedApplicationsStore(store: fixture.store).managedApplications == [editor])

    apps.removeRules(ApplicationRuleScope(apps.managedApplications)) { _ in }
    let restarted = ManagedApplicationsStore(store: fixture.store)
    #expect(restarted.managedApplications.isEmpty)
    restarted.add(editor)
    #expect(ManagedApplicationsStore(store: fixture.store).managedApplications == [editor])
}

@MainActor
@Test func applicationRulesRecognizeOnlyUntouchedLegacyPresets() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let store = fixture.store
    let presets = ApplicationCatalog.legacyPresets
    func reload(_ apps: [KnownApplicationPreset]) -> Set<KnownApplicationPreset> {
        store.saveCodable(apps, forKey: PreferenceKeys.managedApplications)
        return Set(ManagedApplicationsStore(store: store).managedApplications)
    }

    #expect(reload(presets.reversed()).isEmpty)
    var localized = presets
    localized[0].displayName = localized[0].displayName == "微信" ? "WeChat" : "微信"
    #expect(reload(localized).isEmpty)
    let partial = Array(presets.dropFirst())
    #expect(reload(partial) == Set(partial))
    var chosen = presets
    chosen[0].appPath = "/Applications/Editor.app"
    #expect(reload(chosen) == Set(chosen))
    store.saveCodable([AppResultHandlingAssignment(applicationName: presets[0].displayName,
                                                   bundleIdentifier: presets[0].id, mode: .copyResult)],
                      forKey: PreferenceKeys.resultHandlingAssignments)
    #expect(reload(presets) == Set(presets))
}

@MainActor
@Test func applicationRulesRecoverOrphansAndRetainSavedMetadata() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let store = fixture.store
    let editor = KnownApplicationPreset(displayName: "New name", bundleIdentifier: "editor", appPath: "/Applications/Editor.app")
    store.saveCodable([editor], forKey: PreferenceKeys.managedApplications)
    store.saveCodable([AppAutoSelectionAssignment(applicationName: "Old name", bundleIdentifier: "editor", mode: .currentLine)],
                      forKey: PreferenceKeys.autoSelectionAssignments)
    store.saveCodable([AppResultHandlingAssignment(applicationName: "Copy", bundleIdentifier: "copy", mode: .copyResult)],
                      forKey: PreferenceKeys.resultHandlingAssignments)
    store.saveCodable([AppShortcutAssignment(applicationName: "Legacy", bundleIdentifier: "legacy", mode: .fnKey)],
                      forKey: PreferenceKeys.appShortcutAssignments)
    store.saveCodable([AgentShortcutAssignment(bundleIdentifier: "agent", agentID: UUID()), .init(agentID: UUID())],
                      forKey: PreferenceKeys.agentShortcutAssignments)
    store.saveCodable([WorkflowShortcutAssignment(bundleIdentifier: "flow", workflowID: UUID()),
                       .init(bundleIdentifier: "", workflowID: UUID())], forKey: PreferenceKeys.workflowShortcutAssignments)
    store.saveCodable([AppPreferredAgentAssignment(applicationName: "Preferred", bundleIdentifier: "pref", agentID: UUID())],
                      forKey: PreferenceKeys.preferredAppAgentAssignments)
    store.saveCodable([AppDisabledGlobalAgentAssignment(applicationName: "Plain", bundleIdentifier: "plain", agentID: UUID())],
                      forKey: PreferenceKeys.disabledGlobalAgentAssignments)
    store.saveCodable([AppDisabledGlobalWorkflowAssignment(applicationName: "Read", bundleIdentifier: "read", workflowID: UUID())],
                      forKey: PreferenceKeys.disabledGlobalWorkflowAssignments)
    let apps = ManagedApplicationsStore(store: store)
    #expect(apps.application(bundleIdentifier: "editor") == editor)
    #expect(apps.managedApplications.map(\.id).sorted() == ["agent", "copy", "editor", "flow", "legacy", "plain", "pref", "read"])
}

@MainActor
@Test func applicationRulesClearOnlyConfirmedAppsAndPreserveGlobalShortcuts() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let store = fixture.store
    let a = KnownApplicationPreset(displayName: "One", bundleIdentifier: "app.one")
    let b = KnownApplicationPreset(displayName: "Two", bundleIdentifier: "app.two")
    let later = KnownApplicationPreset(displayName: "Later", bundleIdentifier: "app.later")
    let global = AgentShortcutAssignment(agentID: UUID())
    let globalFlow = WorkflowShortcutAssignment(bundleIdentifier: "", workflowID: UUID())
    var agents = [global, .init(bundleIdentifier: a.id, agentID: UUID())]
    var flows = [globalFlow, .init(bundleIdentifier: b.id, workflowID: UUID())]
    func save() {
        store.saveCodable(agents, forKey: PreferenceKeys.agentShortcutAssignments)
        store.saveCodable(flows, forKey: PreferenceKeys.workflowShortcutAssignments)
    }
    save()
    let apps = ManagedApplicationsStore(store: store)
    let scope = ApplicationRuleScope(apps.managedApplications)
    #expect(!scope.includes(nil))
    #expect(!scope.includes(""))
    #expect(!scope.includes(later.id))
    apps.add(later)
    apps.removeRules(scope) { confirmed in
        agents.removeAll { confirmed.includes($0.bundleIdentifier) }
        flows.removeAll { confirmed.includes($0.bundleIdentifier) }
        save()
    }
    #expect(agents == [global])
    #expect(flows == [globalFlow])
    #expect(ManagedApplicationsStore(store: store).managedApplications == [later])
}
