import Foundation
import SwiftUI

protocol SecuredConfiguration: Identifiable, Codable, Equatable where ID == UUID {
    var references: [CredentialReference] { get }
    static func hasValidCredentialIDs(in items: [Self]) -> Bool
    mutating func takeLegacySecrets(into pending: inout [CredentialReference: String])
}

extension AIServiceConfig: SecuredConfiguration {
    var references: [CredentialReference] { credential.map { [$0] } ?? [] }

    static func hasValidCredentialIDs(in items: [Self]) -> Bool {
        // Never let a stale legacy value overwrite a referenced credential.
        items.allSatisfy { service in
            guard let reference = service.credential else { return true }
            return reference.id == service.id && service.apiKey.isEmpty
        }
    }

    mutating func takeLegacySecrets(into pending: inout [CredentialReference: String]) {
        guard !apiKey.isEmpty else { return }
        let reference = CredentialReference(id: id, endpoint: endpointURLString)
        pending[reference] = apiKey
        credential = reference
        apiKey = ""
    }
}

extension CustomWorkflow: SecuredConfiguration {
    var references: [CredentialReference] { customHeaders.compactMap(\.credential) }

    static func hasValidCredentialIDs(in items: [Self]) -> Bool {
        // All workflows share one credential category. Even an empty row
        // reserves its ID for a future save, including legacy migrations.
        var ids = Set<UUID>()
        for workflow in items {
            for header in workflow.customHeaders {
                guard ids.insert(header.id).inserted else { return false }
                if let reference = header.credential {
                    guard reference.id == header.id && header.value.isEmpty else { return false }
                }
            }
        }
        return true
    }

    mutating func takeLegacySecrets(into pending: inout [CredentialReference: String]) {
        for i in customHeaders.indices where !customHeaders[i].value.isEmpty {
            let reference = CredentialReference(id: customHeaders[i].id, endpoint: trimmedEndpointURL)
            pending[reference] = customHeaders[i].value
            customHeaders[i].credential = reference
            customHeaders[i].value = ""
        }
    }
}

/// Configuration edits stay synchronous. Only migration and explicit credential
/// changes touch the Keychain. Unreadable or unmigrated data is never overwritten.
@MainActor
class SecureConfigurations<Item: SecuredConfiguration>: ObservableObject {
    @Published private(set) var items: [Item] = []
    @Published private(set) var isSaving = false
    @Published private(set) var storageIssue: String?
    @Published private(set) var needsMigration = false
    private(set) var isDamaged = false
    // A failed edit can leave the last saved configuration usable. Only an
    // unreadable archive or a pending migration blocks the whole category.
    var blockingIssue: CredentialError? {
        if isDamaged { return .damagedPreferences }
        return needsMigration ? .migrationRequired : nil
    }
    var canEdit: Bool { !isSaving && blockingIssue == nil }

    private let store: UserDefaultsStore
    private let preferenceKey: String
    private let vault: CredentialVault
    private let category: CredentialVault.Category
    private var pending: [CredentialReference: String] = [:]

    // Legacy rows receive references before the Keychain write is verified.
    func isPendingMigration(_ reference: CredentialReference?) -> Bool {
        guard let reference else { return false }
        return pending.keys.contains(reference)
    }

    private static func hasValidIDs(_ items: [Item]) -> Bool {
        var ids = Set<UUID>()
        return items.allSatisfy { ids.insert($0.id).inserted } && Item.hasValidCredentialIDs(in: items)
    }

    init(store: UserDefaultsStore, key: String, vault: CredentialVault, category: CredentialVault.Category,
         defaults: @autoclosure () -> [Item], prepare: ([Item]) -> [Item] = { $0 }) {
        self.store = store
        preferenceKey = key
        self.vault = vault
        self.category = category
        do {
            let saved = try store.readConfiguration([Item].self, forKey: key)
            var initial = prepare(saved ?? defaults())
            guard Self.hasValidIDs(initial) else { throw CredentialError.damagedPreferences }
            for i in initial.indices { initial[i].takeLegacySecrets(into: &pending) }
            needsMigration = !pending.isEmpty
            items = initial
            if !needsMigration, initial != saved { store.saveCodable(initial, forKey: key) }
        } catch {
            isDamaged = true
            storageIssue = CredentialError.damagedPreferences.localizedDescription
        }
    }

    func migrateIfNeeded() async {
        guard needsMigration, !isSaving, !isDamaged else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await vault.update(category, saving: pending)
            store.saveCodable(items, forKey: preferenceKey)
            pending.removeAll()
            storageIssue = nil
            needsMigration = false
        } catch {
            storageIssue = error.localizedDescription
        }
    }

    func edit(_ change: (inout [Item]) -> Void) {
        guard canEdit else { return }
        var updated = items
        change(&updated)
        // An ordinary edit cannot implicitly replace or discard credentials.
        guard Self.hasValidIDs(updated),
              Set(updated.flatMap(\.references)) == Set(items.flatMap(\.references)) else { return }
        commit(updated)
    }

    func changeCredentials(to updated: [Item], saving: [CredentialReference: String] = [:]) async -> Bool {
        guard canEdit, Self.hasValidIDs(updated) else { return false }
        let kept = Set(updated.flatMap(\.references))
        guard saving.keys.allSatisfy(kept.contains) else { return false }
        let removed = items.flatMap(\.references).filter { !kept.contains($0) }
        isSaving = true
        defer { isSaving = false }
        do {
            try await vault.update(category, saving: saving, removing: removed)
            commit(updated)
            storageIssue = nil
            return true
        } catch {
            storageIssue = error.localizedDescription
            return false
        }
    }

    func dismissIssue() {
        if canEdit { storageIssue = nil }
    }

    private func commit(_ updated: [Item]) {
        guard updated != items else { return }
        store.saveCodable(updated, forKey: preferenceKey)
        items = updated
    }
}
