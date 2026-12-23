import Foundation

@MainActor
final class CustomWorkflowManager: SecureConfigurations<CustomWorkflow> {
    static let shared = CustomWorkflowManager()
    var workflows: [CustomWorkflow] { items }

    init(store: UserDefaultsStore = .shared, vault: CredentialVault = .shared) {
        super.init(store: store, key: PreferenceKeys.customWorkflows, vault: vault,
                   category: .workflows, defaults: [])
    }

    func upsert(_ workflow: CustomWorkflow) {
        edit { workflows in
            if let index = workflows.firstIndex(where: { $0.id == workflow.id }) {
                workflows[index] = workflow
            } else {
                workflows.append(workflow)
            }
        }
    }

    func update(_ workflow: CustomWorkflow) {
        guard workflows.contains(where: { $0.id == workflow.id }) else { return }
        upsert(workflow)
    }

    func setHeaderValue(_ value: String?, headerID: UUID, workflowID: UUID) async throws -> Bool {
        var updated = workflows
        guard let i = updated.firstIndex(where: { $0.id == workflowID }),
              let j = updated[i].customHeaders.firstIndex(where: { $0.id == headerID }) else { return false }
        var saving: [CredentialReference: String] = [:]
        if let value {
            let endpoint = updated[i].trimmedEndpointURL
            _ = try HTTPTransport.endpoint(endpoint)
            try HTTPTransport.validateHeader(name: updated[i].customHeaders[j].trimmedName, value: value)
            let reference = CredentialReference(id: headerID, endpoint: endpoint)
            saving[reference] = value
            updated[i].customHeaders[j].credential = reference
        } else {
            updated[i].customHeaders[j].credential = nil
        }
        return await changeCredentials(to: updated, saving: saving)
    }

    @discardableResult
    func removeHeader(_ headerID: UUID, from workflowID: UUID) async -> Bool {
        var updated = workflows
        guard let i = updated.firstIndex(where: { $0.id == workflowID }) else { return false }
        updated[i].customHeaders.removeAll { $0.id == headerID }
        return await changeCredentials(to: updated)
    }

    @discardableResult
    func delete(_ workflow: CustomWorkflow) async -> Bool {
        await changeCredentials(to: workflows.filter { $0.id != workflow.id })
    }
}
