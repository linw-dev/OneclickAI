import Foundation
import Testing
@testable import OneclickAI

/// Tests use a vault scoped to a single test. No access to the login Keychain.
final class MemoryCredentials: CredentialBackend, @unchecked Sendable {
    enum Failure { case none, read, write, ignoreWrite }
    private let lock = NSLock()
    private var items: [String: Data] = [:]
    private var failure = Failure.none
    private var calls = 0
    var accessCount: Int { lock.withLock { calls } }

    func simulate(_ value: Failure) { lock.withLock { failure = value } }
    func read(account: String) throws -> Data? {
        try lock.withLock {
            calls += 1
            if failure == .read { throw CredentialError.unavailable(-128) }
            return items[account]
        }
    }

    func write(_ data: Data?, account: String) throws {
        try lock.withLock {
            calls += 1
            if failure == .write { throw CredentialError.unavailable(-128) }
            if failure != .ignoreWrite { items[account] = data }
        }
    }
}

@MainActor
struct PreferenceFixture {
    let name = "test.oneclick." + UUID().uuidString
    let defaults: UserDefaults
    let store: UserDefaultsStore
    let backend = MemoryCredentials()
    let vault: CredentialVault

    init() {
        defaults = UserDefaults(suiteName: name)!
        store = UserDefaultsStore(defaults: defaults)
        vault = CredentialVault(backend: backend)
    }

    func cleanUp() { defaults.removePersistentDomain(forName: name) }

    func registry() -> AIServiceRegistry {
        AIServiceRegistry(store: store, vault: vault)
    }

    func manager() -> CustomWorkflowManager {
        CustomWorkflowManager(store: store, vault: vault)
    }
}

@MainActor
@Test func requestTargetsKeepTheExactEditedSpellingAcrossRestart() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let before = "https://example.invalid/café", after = "https://example.invalid/cafe\u{301}"
    #expect(before == after && !before.utf8.elementsEqual(after.utf8))

    let registry = fixture.registry()
    var service = try #require(registry.services.first)
    service.baseURL = before
    service.model = "café"
    registry.update(service)
    service.baseURL = after
    registry.update(service)
    let changed = try #require(registry.services.first)
    #expect(changed.baseURL.utf8.elementsEqual(after.utf8))
    service.model = "cafe\u{301}"
    registry.update(service)
    let saved = try #require(fixture.registry().services.first)
    #expect(saved.baseURL.utf8.elementsEqual(after.utf8))
    #expect(saved.model.utf8.elementsEqual(service.model.utf8))

    let manager = fixture.manager()
    var workflow = CustomWorkflow(name: "Example", endpointURL: before)
    manager.upsert(workflow)
    workflow.endpointURL = after
    manager.update(workflow)
    let restored = try #require(fixture.manager().workflows.first)
    #expect(restored.endpointURL.utf8.elementsEqual(after.utf8))
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func firstLaunchChoicesAndServiceIDsSurviveRestart() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    #expect(registry.enabledServices.isEmpty)
    #expect(registry.blockingIssue == nil)
    let ids = registry.services.map(\.id)
    let restarted = AIServiceRegistry(store: UserDefaultsStore(defaults: fixture.defaults), vault: fixture.vault)
    #expect(restarted.services.map(\.id) == ids)
    #expect(fixture.defaults.string(forKey: PreferenceKeys.defaultResultHandlingMode) == AIResultHandlingMode.showFloatingPanel.rawValue)
    #expect(fixture.defaults.double(forKey: PreferenceKeys.resultFloatingDisplayDuration) == 0)
    #expect(!HistoryStore(store: fixture.store).isRecording)
    let last = try #require(ids.last)
    registry.setEnabled(true, for: last)
    #expect(registry.services.first?.id == last)
    registry.move(draggedServiceID: last, to: ids[2])
    #expect(registry.services[3].id == last)
    #expect(registry.services.map(\.priority) == Array(ids.indices))
    #expect(fixture.registry().services == registry.services)
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func savedPresetsAloneNeverAuthorizeHistoryOrReplacement() throws {
    let oldItem = HistoryFixture().item(1)
    let history = try UserDefaultsStore.makeEncoder().encode([oldItem])
    for key in [PreferenceKeys.serviceConfigs, PreferenceKeys.agents, PreferenceKeys.historyRecords,
                PreferenceKeys.agentShortcutAssignments, PreferenceKeys.customWorkflows] {
        let name = "test.upgrade." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let hasArchive = key == PreferenceKeys.historyRecords
        let original = hasArchive ? history : Data("[]".utf8)
        defaults.set(original, forKey: key)
        for _ in 0..<2 {
            let store = UserDefaultsStore(defaults: defaults)
            let records = HistoryStore(store: store)
            #expect(!records.isRecording && records.recorder == nil)
            #expect(defaults.object(forKey: PreferenceKeys.recordHistory) as? Bool == false)
            #expect(defaults.string(forKey: PreferenceKeys.defaultResultHandlingMode)
                    == AIResultHandlingMode.showFloatingPanel.rawValue)
            #expect(records.items == (hasArchive ? [oldItem] : []))
            #expect(defaults.data(forKey: key) == original)
        }
    }
}

@MainActor
@Test func explicitReplacementAndLocalHistoryChoicesRemainIndependent() throws {
    let name = "test.upgrade.explicit." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(true, forKey: PreferenceKeys.autoApplyReplacement)
    defaults.set(false, forKey: PreferenceKeys.recordHistory)
    let assignment = AppResultHandlingAssignment(applicationName: "Editor", bundleIdentifier: "test.editor",
                                                mode: .showFloatingPanel)
    let data = try UserDefaultsStore.makeEncoder().encode([assignment])
    defaults.set(data, forKey: PreferenceKeys.resultHandlingAssignments)
    let initial = UserDefaultsStore(defaults: defaults)
    #expect(defaults.string(forKey: PreferenceKeys.defaultResultHandlingMode)
            == AIResultHandlingMode.replaceSelection.rawValue)
    let records = HistoryStore(store: initial)
    #expect(!records.isRecording)
    records.isRecording = true
    defaults.set(AIResultHandlingMode.appendAfterSelection.rawValue, forKey: PreferenceKeys.defaultResultHandlingMode)
    let restored = UserDefaultsStore(defaults: defaults)
    #expect(defaults.string(forKey: PreferenceKeys.defaultResultHandlingMode)
            == AIResultHandlingMode.appendAfterSelection.rawValue)
    #expect(HistoryStore(store: restored).isRecording)
    #expect(defaults.data(forKey: PreferenceKeys.resultHandlingAssignments) == data)
}

@MainActor
@Test func existingPreferencesKeepHistoryAndExplicitWindowChoices() throws {
    let name = "test.existing." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(Data("[]".utf8), forKey: PreferenceKeys.agents)
    defaults.set(false, forKey: PreferenceKeys.autoApplyReplacement)
    defaults.set(true, forKey: PreferenceKeys.recordHistory)
    defaults.set(14.0, forKey: PreferenceKeys.resultFloatingDisplayDuration)
    let store = UserDefaultsStore(defaults: defaults)
    #expect(defaults.string(forKey: PreferenceKeys.defaultResultHandlingMode) == AIResultHandlingMode.showFloatingPanel.rawValue)
    #expect(defaults.double(forKey: PreferenceKeys.resultFloatingDisplayDuration) == 14)
    #expect(HistoryStore(store: store).isRecording)
}

@MainActor
@Test func migrationOnlyCommitsAfterVerificationAndNeverSerializesASecret() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let key = PreferenceKeys.serviceConfigs
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    service.isEnabled = true
    service.apiKey = "example-migration-secret"
    let safeData = try JSONEncoder().encode(service)
    #expect(!String(decoding: safeData, as: UTF8.self).contains(service.apiKey))
    var legacy = try #require(JSONSerialization.jsonObject(with: safeData) as? [String: Any])
    legacy["apiKey"] = service.apiKey
    let original = try JSONSerialization.data(withJSONObject: [legacy])
    fixture.defaults.set(original, forKey: key)
    let registry = fixture.registry()
    #expect(registry.needsMigration)
    let message = CredentialError.migrationRequired.localizedDescription
    #expect(registry.blockingIssue?.localizedDescription == message)
    let savedBinding = AgentServiceBinding(serviceID: UUID())
    let preserved = registry.reconciledBindings([savedBinding]) { _, _ in
        Issue.record("Overrides must not change until migration completes")
        return savedBinding
    }
    #expect(preserved == [savedBinding])
    #expect(registry.enabledServices.isEmpty)
    #expect(registry.services.first?.apiKey.isEmpty == true)
    for failure in [MemoryCredentials.Failure.read, .write, .ignoreWrite] {
        fixture.backend.simulate(failure)
        await registry.migrateIfNeeded()
        registry.setEnabled(false, for: service.id)
        #expect(registry.needsMigration && !registry.canEdit)
        #expect(registry.storageIssue != nil)
        #expect(registry.blockingIssue?.localizedDescription == message)
        #expect(fixture.defaults.data(forKey: key) == original)
    }
    fixture.backend.simulate(.none)
    await registry.migrateIfNeeded()
    #expect(registry.canEdit && !registry.needsMigration)
    #expect(registry.blockingIssue == nil)
    #expect(registry.storageIssue == nil)
    let disk = try #require(fixture.defaults.data(forKey: key))
    #expect(!String(decoding: disk, as: UTF8.self).contains(service.apiKey))
    let count = fixture.backend.accessCount
    let restarted = fixture.registry()
    let migrated = try #require(restarted.enabledServices.first)
    #expect(fixture.backend.accessCount == count)
    let values = try await fixture.vault.values(migrated.references, for: migrated.endpointURLString, in: .providers)
    #expect(values[service.id] == service.apiKey)
}

@MainActor
@Test func credentialsAreScopedToTheSavedOriginAndDeletionIsRecoverable() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    var config = registry.addCustomService()
    #expect(registry.services.first == config)
    config.baseURL = "https://example.test/v1"
    registry.update(config)
    #expect(fixture.registry().services.first == config)
    let success = try await registry.setAPIKey("example-value", for: config.id)
    #expect(success)
    let ref = try #require(fixture.registry().services.first { $0.id == config.id }?.credential)
    #expect(ref.matches("https://EXAMPLE.test:443/v2"))
    for unsafe in ["https://elsewhere.test/v1", "http://example.test/v1", "https://example.test:8443/v1"] {
        await #expect(throws: CredentialError.self) {
            _ = try await fixture.vault.values([ref], for: unsafe, in: .providers)
        }
    }
    fixture.backend.simulate(.write)
    let deleted = await registry.delete(config)
    #expect(!deleted)
    #expect(registry.storageIssue != nil && registry.blockingIssue == nil)
    #expect(registry.services.contains { $0.id == config.id })
    fixture.backend.simulate(.none)
    registry.setEnabled(true, for: config.id)
    registry.setEnabled(false, for: config.id)
    #expect(fixture.registry().services.contains { $0.credential == ref })
    let removed = await registry.delete(config)
    #expect(removed)
    #expect(try fixture.backend.read(account: "providers") == nil)
    #expect(!fixture.registry().services.contains { $0.id == config.id })
}

@MainActor
@Test func workflowHeaderMigrationAndEditing() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let key = PreferenceKeys.customWorkflows
    let original = #"[{"name":"Résumé","endpointURL":"https://flows.example.test","apiKeyHeaderName":"Authorization","apiKeyHeaderPrefix":"Bearer ","apiKey":"old-value"}]"#
    fixture.defaults.set(Data(original.utf8), forKey: key)
    let manager = fixture.manager()
    #expect(manager.needsMigration)
    #expect(manager.blockingIssue?.localizedDescription == CredentialError.migrationRequired.localizedDescription)
    await manager.migrateIfNeeded()
    #expect(manager.blockingIssue == nil)
    var workflow = try #require(manager.workflows.first)
    let header = try #require(workflow.customHeaders.first)
    #expect(header.value.isEmpty)
    let values = try await fixture.vault.values(workflow.references, for: workflow.endpointURL, in: .workflows)
    #expect(values[header.id] == "Bearer old-value")
    workflow.name = "New "
    let another = CustomWorkflowHeader()
    workflow.customHeaders.append(another)
    manager.update(workflow)
    #expect(manager.workflows.first?.name == "New ")
    #expect(manager.workflows.first?.customHeaders.last == another)
    workflow.customHeaders[1].name = "X-Example"
    manager.update(workflow)
    let saved = try await manager.setHeaderValue("new-value", headerID: another.id, workflowID: workflow.id)
    #expect(saved)
    let disk = try #require(fixture.defaults.data(forKey: key))
    #expect(!String(decoding: disk, as: UTF8.self).contains("-value"))
    let restored = try #require(fixture.manager().workflows.first)
    #expect(restored.references.count == 2)
    let removed = await manager.removeHeader(header.id, from: workflow.id)
    #expect(removed)
    #expect(fixture.manager().workflows.first?.customHeaders.count == 1)
    await manager.delete(workflow)
    #expect(try fixture.backend.read(account: "workflows") == nil)
}

@MainActor
@Test func ambiguousCredentialOwnersKeepTheArchiveReadOnly() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let endpoint = "https://workflow.invalid"
    let first = CustomWorkflowHeader(name: "X-First")
    var saved = first
    saved.credential = CredentialReference(id: saved.id, endpoint: endpoint)
    let other = CustomWorkflowHeader()
    var mismatch = saved
    mismatch.credential = CredentialReference(id: other.id, endpoint: endpoint)
    let key = PreferenceKeys.customWorkflows
    for (left, right) in [([saved, first], []), ([saved], [first]), ([first], [first]), ([mismatch, other], [])] {
        let workflows = [CustomWorkflow(name: "One", endpointURL: endpoint, customHeaders: left),
                         CustomWorkflow(name: "Two", endpointURL: endpoint, customHeaders: right)]
        let data = try JSONEncoder().encode(workflows)
        fixture.defaults.set(data, forKey: key)
        let manager = fixture.manager()
        #expect(manager.isDamaged && !manager.canEdit && manager.workflows.isEmpty)
        manager.upsert(workflows[0])
        await manager.migrateIfNeeded()
        #expect(fixture.defaults.data(forKey: key) == data)
    }

    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    let second = AIServiceConfig.preset(kind: .openAI, priority: 1)
    provider.credential = CredentialReference(id: second.id, endpoint: provider.endpointURLString)
    let data = try JSONEncoder().encode([provider, second])
    fixture.defaults.set(data, forKey: PreferenceKeys.serviceConfigs)
    let registry = fixture.registry()
    #expect(registry.isDamaged && registry.enabledServices.isEmpty)
    registry.setEnabled(true, for: provider.id)
    #expect(fixture.defaults.data(forKey: PreferenceKeys.serviceConfigs) == data)
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func emptyHeaderRowsReserveIDsOnlyWithinTheirCredentialCategory() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    let service = try #require(registry.services.first)
    let endpoint = "https://workflow.invalid"
    let header = CustomWorkflowHeader(id: service.id, name: "X-Example")
    let workflow = CustomWorkflow(name: "One", endpointURL: endpoint, customHeaders: [header])
    let manager = fixture.manager()
    manager.upsert(workflow)
    let providerSaved = try await registry.setAPIKey("provider-value", for: service.id)
    let headerSaved = try await manager.setHeaderValue("header-value", headerID: header.id, workflowID: workflow.id)
    #expect(providerSaved && headerSaved)
    let calls = fixture.backend.accessCount
    let duplicate = CustomWorkflow(name: "Two", endpointURL: endpoint, customHeaders: [header])
    manager.upsert(duplicate)
    #expect(manager.workflows.count == 1)
    let current = try #require(manager.workflows.first)
    let reference = try #require(current.references.first)
    let accepted = await manager.changeCredentials(to: [current, duplicate], saving: [reference: "ignored"])
    #expect(!accepted)
    let restored = try #require(fixture.manager().workflows.first)
    let saved = try #require(fixture.registry().services.first)
    #expect(restored == current && fixture.backend.accessCount == calls)
    let workflowValues = try await fixture.vault.values(restored.references, for: endpoint, in: .workflows)
    let providerValues = try await fixture.vault.values(saved.references, for: saved.endpointURLString, in: .providers)
    #expect(workflowValues[header.id] == "header-value")
    #expect(providerValues[service.id] == "provider-value")
}

@MainActor
@Test func unreadablePreferencesArePreserved() async {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let damaged = Data("not JSON".utf8)
    fixture.defaults.set(damaged, forKey: PreferenceKeys.serviceConfigs)
    let registry = fixture.registry()
    #expect(registry.isDamaged && !registry.canEdit)
    #expect(registry.blockingIssue?.localizedDescription == CredentialError.damagedPreferences.localizedDescription)
    await registry.resetToDefaults()
    #expect(fixture.defaults.data(forKey: PreferenceKeys.serviceConfigs) == damaged)
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func oneUnreadableArchiveDoesNotDisableIndependentSettings() async {
    let bad = Data("unknown settings format".utf8)
    let providerKey = PreferenceKeys.serviceConfigs
    let workflowKey = PreferenceKeys.customWorkflows
    for key in [providerKey, workflowKey] {
        let fixture = PreferenceFixture()
        defer { fixture.cleanUp() }
        fixture.defaults.set(bad, forKey: key)
        let registry = fixture.registry()
        let manager = fixture.manager()
        await registry.migrateIfNeeded()
        await manager.migrateIfNeeded()
        registry.dismissIssue()
        manager.dismissIssue()
        #expect((registry.blockingIssue == nil) == (key != providerKey))
        #expect((manager.blockingIssue == nil) == (key != workflowKey))
        let reason = CredentialError.damagedPreferences.localizedDescription
        if key == providerKey {
            #expect(registry.storageIssue == reason && registry.enabledServices.isEmpty)
            let workflow = CustomWorkflow(name: "Local example")
            manager.upsert(workflow)
            #expect(fixture.manager().workflows == [workflow])
        } else {
            #expect(manager.storageIssue == reason && manager.workflows.isEmpty)
            let provider = registry.addCustomService()
            #expect(fixture.registry().services.first == provider)
        }
        #expect(fixture.defaults.data(forKey: key) == bad && fixture.backend.accessCount == 0)
    }
}

@MainActor
@Test func credentialReadbackMustMatchEveryUTF8Byte() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let endpoint = "https://example.invalid"
    let reference = CredentialReference(endpoint: endpoint)
    let first = "café", second = "cafe\u{301}"
    #expect(first == second && !first.utf8.elementsEqual(second.utf8))
    try await fixture.vault.update(.providers, saving: [reference: first])
    fixture.backend.simulate(.ignoreWrite)
    await #expect(throws: CredentialError.self) {
        try await fixture.vault.update(.providers, saving: [reference: second])
    }
    fixture.backend.simulate(.none)
    try await fixture.vault.update(.providers, saving: [reference: second])
    let data = try #require(try fixture.backend.read(account: "providers"))
    let entries = try JSONDecoder().decode([String: [String: String]].self, from: data)
    let stored = try #require(entries[reference.id.uuidString]?["value"])
    #expect(stored.utf8.elementsEqual(second.utf8))
}

@MainActor
@Test func headerCorrectionsKeepTheirExactSpelling() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    var service = try #require(registry.services.first)
    let invalid = "X-\u{212A}ey", valid = "X-Key"
    #expect(invalid == valid)
    #expect(throws: AIServiceError.self) { try HTTPTransport.validateHeader(name: invalid, value: "sample") }
    try HTTPTransport.validateHeader(name: valid, value: "sample")
    service.apiKeyHeaderName = invalid
    service.apiKeyPrefix = "Café "
    registry.update(service)
    service.apiKeyHeaderName = valid
    registry.update(service)
    let corrected = try #require(fixture.registry().services.first)
    #expect(corrected.apiKeyHeaderName.utf8.elementsEqual(valid.utf8))
    service.apiKeyPrefix = "Cafe\u{301} "
    registry.update(service)
    let after = try #require(fixture.registry().services.first)
    #expect(after.apiKeyPrefix.utf8.elementsEqual(service.apiKeyPrefix.utf8))

    let manager = fixture.manager()
    var workflow = CustomWorkflow(name: "Test", customHeaders: [.init(name: invalid)])
    manager.upsert(workflow)
    workflow.customHeaders[0].name = valid
    manager.update(workflow)
    let header = try #require(fixture.manager().workflows.first?.customHeaders.first)
    #expect(header.name.utf8.elementsEqual(valid.utf8))
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func mixedCredentialFormatsNeverReplaceExistingReferences() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    provider.credential = CredentialReference(id: provider.id, endpoint: provider.endpointURLString)
    let encoded = try JSONEncoder().encode(provider)
    var record = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    record["apiKey"] = "legacy"
    let original = try JSONSerialization.data(withJSONObject: [record])
    fixture.defaults.set(original, forKey: PreferenceKeys.serviceConfigs)
    let registry = fixture.registry()
    #expect(registry.isDamaged && !registry.needsMigration && !registry.canEdit)
    await registry.migrateIfNeeded()
    #expect(fixture.defaults.data(forKey: PreferenceKeys.serviceConfigs) == original)

    let id = UUID().uuidString
    let rows = [
        #"{"customHeaders":[{"id":"\#(id)","name":"X-Example","value":"legacy","credential":{"id":"\#(id)"}}]}"#,
        #"{"customHeaders":[{"id":"\#(id)","name":"X-Example","value":""}],"apiKey":"legacy","apiKeyHeaderName":"Authorization"}"#,
        #"{"apiKey":"legacy"}"#,
    ]
    for row in rows {
        let data = Data("[\(row)]".utf8)
        fixture.defaults.set(data, forKey: PreferenceKeys.customWorkflows)
        let manager = fixture.manager()
        #expect(manager.isDamaged && !manager.needsMigration && !manager.canEdit)
        await manager.migrateIfNeeded()
        #expect(fixture.defaults.data(forKey: PreferenceKeys.customWorkflows) == data)
    }
    #expect(fixture.backend.accessCount == 0)
}

@Test func invalidPublicHeaderSettingsStopBeforeCredentialLookup() async throws {
    let backend = MemoryCredentials()
    let vault = CredentialVault(backend: backend)
    let agent = AIAgent.defaults[0]
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    provider.baseURL = "https://example.invalid"
    for (name, prefix) in [("X-\u{212A}ey", "valid"), ("X-Key", "invalid\r\n")] {
        provider.apiKeyHeaderName = name
        provider.apiKeyPrefix = prefix
        provider.credential = nil
        #expect(provider.setupIssue == nil)
        provider.credential = CredentialReference(id: provider.id, endpoint: provider.baseURL)
        let client = OpenAICompatibleService(config: provider, vault: vault)
        #expect(provider.setupIssue != nil)
        #expect(throws: AIServiceError.self) { try client.requestIdentity(for: agent) }
        await #expect(throws: AIServiceError.self) {
            _ = try await client.transform(text: "fixture", agent: agent)
        }
    }
    #expect(backend.accessCount == 0)
}

@MainActor
@Test func providerUpgradePreservesLegacyCredentialsAndAddsIndependentPresets() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    var original = AIServiceConfig.preset(kind: .custom, priority: 0)
    original.baseURL = "http://127.0.0.1:8317/v1"
    original.model = "private-model"
    original.isEnabled = true
    original.credential = CredentialReference(id: original.id, endpoint: original.endpointURLString)
    var named = AIServiceConfig.preset(kind: .custom, priority: 1)
    named.displayName = "Local service"
    let data = try UserDefaultsStore.makeEncoder().encode([original, named])
    let legacy = String(decoding: data, as: UTF8.self)
        .replacingOccurrences(of: AIProviderKind.custom.rawValue, with: "CLIProxyAPI")
    fixture.defaults.set(Data(legacy.utf8), forKey: PreferenceKeys.serviceConfigs)
    let registry = fixture.registry()
    #expect(registry.services == [original, named])
    let added = registry.addService(kind: .openAI)
    #expect(added.model == "gpt-5.4-mini" && added.credential == nil && !added.isEnabled)
    #expect(registry.enabledServices == [original])
    #expect(fixture.registry().services == registry.services)
    #expect(fixture.backend.accessCount == 0)
}

@Test func providerPresetsUseDistinctDisabledChatEndpoints() throws {
    let presets = AIServiceConfig.defaultPresets
    #expect(presets.map(\.providerKind) == AIProviderKind.presets)
    #expect(!AIProviderKind.presets.contains(.custom))
    #expect(AIProviderKind(rawValue: "CLIProxyAPI") == nil)
    #expect(Set(presets.map(\.id)).isDisjoint(with: AIServiceConfig.defaultPresets.map(\.id)))
    for service in presets {
        #expect(!service.isEnabled && service.credential == nil && service.apiKey.isEmpty)
        let url = try HTTPTransport.endpoint(service.endpointURLString)
        #expect(url.path.hasSuffix("/chat/completions"))
        #expect(url.scheme == "https" || url.host == "127.0.0.1")
        #expect((service.chatEndpointIssue != nil) == service.baseURL.contains("YOUR-"))
        #expect(service.openAIModelIssue == nil)
    }
}
