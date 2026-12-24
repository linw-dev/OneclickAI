import Foundation

/// Resolve an action before touching another app. Activation and a simulated
/// copy can both yield to settings edits. Never retarget captured text.
struct SelectionPlan: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        case local(LocalTextAction)
        case agent(ProviderQuery.Configuration)
        case workflow(CustomWorkflow, AIResultHandlingMode)

        func validate() throws(Failure) {
            switch self {
            case .agent(let configuration):
                if let issue = configuration.setupIssue {
                    throw Failure(issue, settings: configuration.eligible.isEmpty ? .agents : .services)
                }
            case .workflow(let workflow, _):
                if let issue = workflow.selectionSetupIssue {
                    throw Failure(issue, settings: .workflows, workflowID: workflow.id)
                }
            case .local: break
            }
        }
    }

    struct Failure: Error {
        let message: String
        let settings: SettingsTab?
        let workflowID: UUID?

        init(_ message: String, settings: SettingsTab? = nil, workflowID: UUID? = nil) {
            self.message = message
            self.settings = settings
            self.workflowID = workflowID
        }
    }

    let action: Action
    let autoSelection: AutoSelectionMode

    var includeFullText: Bool {
        if case .workflow(let workflow, _) = action { return workflow.requiresFullText }
        return false
    }

    private func matches(_ other: Self?) -> Bool {
        guard let other, self == other else { return false }
        // Swift strings compare canonically. URL paths can distinguish those bytes.
        switch (action, other.action) {
        case let (.agent(a), .agent(b)):
            return zip(a.eligible, b.eligible).allSatisfy { $0.baseURL.utf8.elementsEqual($1.baseURL.utf8) }
        case let (.workflow(a, _), .workflow(b, _)):
            return a.endpointURL.utf8.elementsEqual(b.endpointURL.utf8)
        default:
            return true
        }
    }

    @MainActor
    static func capture(
        resolve: () throws(Failure) -> Self,
        activate: () async -> Bool,
        read: (AutoSelectionMode, Bool) async -> SelectionSnapshot?
    ) async throws(Failure) -> (Action, SelectionSnapshot) {
        let plan = try resolve()
        try plan.action.validate()
        let changed = Failure(tr("选区处理设置已更改，未发送文本。请重新操作。"))
        let unavailable = Failure(tr("未获取到选区，请选中文本后重试"))
        guard !Task.isCancelled, await activate() else { throw unavailable }
        guard !Task.isCancelled, plan.matches(try? resolve()) else { throw changed }
        guard let selection = await read(plan.autoSelection, plan.includeFullText) else { throw unavailable }
        guard !Task.isCancelled, plan.matches(try? resolve()) else { throw changed }
        return (plan.action, selection)
    }
}

extension CustomWorkflow {
    /// Check only public settings. Reading the Keychain and rendering the
    /// request body still belong to the explicit execution path.
    var selectionSetupIssue: String? {
        let endpoint = trimmedEndpointURL
        if endpoint.isEmpty { return tr("当前工作流尚未填写请求 URL，请先在工作流页完成配置") }
        guard (try? HTTPTransport.endpoint(endpoint)) != nil else {
            return tr("当前工作流的请求 URL 无效，请先在工作流页修正")
        }
        if references.contains(where: { !$0.matches(endpoint) }) {
            return CredentialError.changedDestination.localizedDescription
        }
        for header in customHeaders where !header.trimmedName.isEmpty {
            guard header.credential != nil || !header.trimmedValue.isEmpty else {
                return tr("请先保存自定义请求头的值，或移除该请求头。")
            }
            do { try HTTPTransport.validateHeader(name: header.trimmedName, value: header.trimmedValue) }
            catch { return error.localizedDescription }
        }
        return nil
    }
}
