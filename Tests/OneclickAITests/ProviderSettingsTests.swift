import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

@Test func providerPickerSearchUsesAliasesAndKeepsPriorityOrder() {
    let us = AIServiceConfig.preset(kind: .qwenIntl, priority: 0)
    let cn = AIServiceConfig.preset(kind: .qwen, priority: 1)
    let openAI = AIServiceConfig.preset(kind: .openAI, priority: 2)
    let providers = [us, cn, openAI]
    let all = ProviderSettingsList(providers, search: "  \n")
    #expect(all.services == providers && !all.isFiltering)
    let alias = ProviderSettingsList(providers, search: "  阿里云 ")
    #expect(alias.services == [us, cn] && alias.isFiltering)
    #expect(ProviderSettingsList(providers, search: "GPT-5.4").services == [openAI])
    #expect(ProviderSettingsList(providers, search: "api.openai.com").services == [openAI])
    #expect(ProviderSettingsList(providers, search: "missing.invalid").services.isEmpty)
}

@Test func providerPickerDistinguishesDuplicatePresetsAndFallsBackToType() {
    var first = AIServiceConfig.preset(kind: .openAI, priority: 0)
    first.displayName = "  \n"
    var second = AIServiceConfig.preset(kind: .openAI, priority: 1)
    second.displayName = "  Office  "
    #expect(ProviderSettingsList.name(of: first) == "OpenAI")
    #expect(ProviderSettingsList.name(of: second) == "Office")
    let list = ProviderSettingsList([first, second], search: "OFFICE")
    #expect(list.services.map(\.id) == [second.id])
}

@Test func providerPickerArrowsClampAndKeepIdentityAcrossReordering() {
    let a = AIServiceConfig.preset(kind: .qwen, priority: 0)
    let b = AIServiceConfig.preset(kind: .ollama, priority: 1)
    let list = ProviderSettingsList([a, b], search: "")
    #expect(list.highlightedID(nil) == a.id)
    #expect(list.highlightedID(a.id, movingBy: -1) == a.id)
    #expect(list.highlightedID(a.id, movingBy: 1) == b.id)
    #expect(list.highlightedID(b.id, movingBy: 1) == b.id)
    #expect(list.highlightedID(b.id, movingBy: -1) == a.id)
    #expect(ProviderSettingsList([b, a], search: "").highlightedID(b.id) == b.id)
    #expect(ProviderSettingsList([a, b], search: "ollama").highlightedID(a.id) == b.id)
    #expect(ProviderSettingsList([a, b], search: "missing.invalid").highlightedID(a.id) == nil)
}

@Test func providerOverviewFollowsVisibleSectionsAcrossSearchAndKeyboardNavigation() {
    let off = AIServiceConfig.preset(kind: .qwen, priority: 0)
    var first = AIServiceConfig.preset(kind: .openAI, priority: 1)
    first.isEnabled = true
    var second = AIServiceConfig.preset(kind: .qwen, priority: 2)
    second.isEnabled = true
    second.model = "other"
    let rows = [off, first, second]
    let all = ProviderSettingsList(rows, search: "")
    #expect(all.enabled == [first, second])
    #expect(all.disabled == [off])
    #expect(all.highlightedID(nil) == first.id)
    #expect(all.highlightedID(second.id, movingBy: 1) == off.id)
    #expect(all.highlightedID(off.id, movingBy: -1) == second.id)

    let filtered = ProviderSettingsList(rows, search: "  通义千问 ")
    #expect(filtered.isFiltering)
    #expect(filtered.enabled == [second])
    #expect(filtered.disabled == [off])
    #expect(filtered.highlightedID(first.id) == second.id)
    #expect(ProviderSettingsList(rows, search: "other").services == [second])
    let empty = ProviderSettingsList([], search: "")
    #expect(empty.enabled.isEmpty && empty.disabled.isEmpty)
    #expect(empty.highlightedID(off.id, movingBy: 1) == nil)
}

@MainActor
@Test func enabledMovesRespectSectionOffsetsAndPreserveDisabledRecords() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let rows = (0..<6).map { index in
        var service = AIServiceConfig.preset(kind: .openAI, priority: index)
        service.isEnabled = !index.isMultiple(of: 2)
        service.credential = CredentialReference(id: service.id, endpoint: service.endpointURLString)
        return service
    }
    fixture.store.saveCodable(rows, forKey: PreferenceKeys.serviceConfigs)
    let registry = fixture.registry()
    registry.moveEnabled(fromOffsets: IndexSet([0, 2]), toOffset: 3)
    var expected = rows
    expected.swapAt(1, 3)
    expected[1].priority = 1
    expected[3].priority = 3
    #expect(registry.services == expected)
    #expect(fixture.registry().services == expected)
    registry.moveEnabled(fromOffsets: IndexSet(integer: 1), toOffset: 0)
    #expect(registry.services == rows)

    // Each of these offsets would be valid in the full registry.
    registry.moveEnabled(fromOffsets: IndexSet([0, 3]), toOffset: 2)
    registry.moveEnabled(fromOffsets: IndexSet(integer: 0), toOffset: 4)
    #expect(registry.services == rows)
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func enablingAnotherIdenticallyNamedProviderDoesNotChangeThePrimary() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let other = AIServiceConfig.preset(kind: .openAI, priority: 0)
    var primary = AIServiceConfig.preset(kind: .openAI, priority: 1)
    primary.isEnabled = true
    let spare = AIServiceConfig.preset(kind: .openAI, priority: 2)
    fixture.store.saveCodable([other, primary, spare], forKey: PreferenceKeys.serviceConfigs)
    let registry = fixture.registry()
    registry.setEnabled(true, for: spare.id)
    #expect(registry.enabledServices.map(\.id) == [primary.id, spare.id])
    registry.setEnabled(false, for: primary.id)
    registry.setEnabled(true, for: UUID())
    registry.moveEnabled(fromOffsets: IndexSet(integer: 1), toOffset: 0)
    let list = ProviderSettingsList(fixture.registry().services, search: "OpenAI")
    #expect(list.enabled.map(\.id) == [spare.id])
    #expect(list.disabled.map(\.id) == [primary.id, other.id])
    #expect(fixture.backend.accessCount == 0)
}

@Test func connectionTestRemainsValidOnlyForTheSameProbe() {
    let service = AIServiceConfig.preset(kind: .openAI, priority: 1)
    let inputs = service.connectionTestInputs
    var renamed = service
    renamed.displayName = "Work"
    renamed.isEnabled.toggle()
    renamed.priority = 3
    renamed.modelParameters = []
    #expect(renamed.connectionTestInputs == inputs)

    var edited = service
    edited.model = "other"
    #expect(edited.connectionTestInputs != inputs)
    edited = service
    edited.baseURL = "https://example.invalid"
    #expect(edited.connectionTestInputs != inputs)
    edited = service
    edited.credential = CredentialReference(id: service.id, endpoint: service.endpointURLString)
    #expect(edited.connectionTestInputs != inputs)
    edited = service
    edited.streamResponses.toggle()
    #expect(edited.connectionTestInputs != inputs)
}

/// Drive the actual search field in a hidden window. Keep all persistence
/// scoped to the fixture and never submit a provider request.
@MainActor
@Test func providerOverviewSearchOpensDetailAndRestoresQueryOnBack() async throws {
    _ = NSApplication.shared
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let active = AppState.shared
    let previous = active.selectedProviderSettingsID
    active.selectedProviderSettingsID = nil
    defer { active.selectedProviderSettingsID = previous }
    let registry = fixture.registry()
    let first = try #require(registry.services.first { $0.providerKind == .qwen })
    let second = try #require(registry.services.first { $0.providerKind == .qwenIntl })
    registry.setEnabled(true, for: second.id)

    let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 702, height: 560),
                          styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.contentView = nil; window.close() }
    let view = ServiceSettingsTab().environmentObject(registry).environmentObject(active)
        .environmentObject(AIAgentManager(store: fixture.store))
        .environment(\.accessibilityEnabled, true)
    let host = NSHostingView(rootView: view)
    window.contentView = host
    window.setContentSize(.init(width: 702, height: 560))
    func field(in view: NSView) -> SettingsQueryField.Field? {
        if let search = view as? SettingsQueryField.Field { return search }
        for child in view.subviews {
            if let search = field(in: child) { return search }
        }
        return nil
    }

    host.layoutSubtreeIfNeeded()
    try await waitForAppState { field(in: host)?.actions != nil }
    let search = try #require(field(in: host))
    search.stringValue = "通义千问"
    search.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    try await waitForAppState { search.actions?.value == "通义千问" }
    #expect(active.selectedProviderSettingsID == nil)
    search.actions?.move(1)
    host.layoutSubtreeIfNeeded()
    search.actions?.submit()
    try await waitForAppState { active.selectedProviderSettingsID == first.id && field(in: host) == nil }
    registry.setEnabled(true, for: first.id)
    host.layoutSubtreeIfNeeded()
    #expect(active.selectedProviderSettingsID == first.id)
    let back = try #require((host.accessibilityChildren() ?? []).map { $0 as AnyObject }.first {
        $0.accessibilityRole?() == .button && $0.accessibilityLabel?() == tr("供应商")
    })
    _ = back.accessibilityPerformPress?()
    try await waitForAppState { field(in: host)?.stringValue == "通义千问" }
    let restored = try #require(field(in: host))
    restored.actions?.cancel()
    try await waitForAppState { restored.stringValue.isEmpty }
    #expect(active.selectedProviderSettingsID == nil)
    #expect(!window.isVisible && fixture.backend.accessCount == 0)
}

@Test func providerDragUsesEnabledRowCoordinatesAndRejectsMisses() {
    let ids = [UUID(), UUID(), UUID()]
    let plan = ProviderReorder(order: ids)
    func slot(_ x: CGFloat, _ y: CGFloat, _ id: UUID) -> Int? {
        plan.destination(at: .init(x: x, y: y), width: 620, dragging: id)
    }
    #expect(slot(30, 20, ids[2]) == 0)
    #expect(slot(290, 132, ids[0]) == 3)
    #expect(slot(25, 63, ids[1]) == nil)
    #expect(slot(35, 221, ids[0]) == nil)
    #expect(slot(750, 28, ids[1]) == nil)
    #expect(slot(10, 26, UUID()) == nil)
}
