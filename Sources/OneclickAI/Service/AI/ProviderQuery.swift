import Foundation
import os

extension AIServiceConfig {
    // Reject invalid public header settings before capturing a selection
    // or reading a saved key. Keyless servers never send this header.
    func validateAuthorizationHeader() throws {
        guard credential != nil || !apiKey.isEmpty else { return }
        try HTTPTransport.validateHeader(name: apiKeyHeaderName, value: apiKeyPrefix + apiKey)
    }

    var authorizationHeaderIssue: String? {
        do { try validateAuthorizationHeader() }
        catch { return error.localizedDescription }
        return nil
    }

    /// Never correct a destination silently. In particular, keys saved for
    /// the platform website must not be sent to the API host automatically.
    var chatEndpointIssue: String? {
        guard let url = try? HTTPTransport.endpoint(endpointURLString), let host = url.host?.lowercased() else {
            return tr("请检查地址、协议和端口。")
        }
        if host == "your-resource.openai.azure.com" ||
            (host.hasPrefix("your-workspace-id.") && host.hasSuffix(".maas.aliyuncs.com")) {
            return tr("请将 Base URL 中的占位符替换为你的资源名称或工作空间 ID。")
        }
        let websites = ["platform.openai.com", "openai.com", "www.openai.com", "developers.openai.com",
                        "chat.openai.com", "chatgpt.com"]
        if websites.contains(host.trimmingCharacters(in: CharacterSet(charactersIn: "."))) {
            return tr("这是 OpenAI 网站地址。请将 Base URL 改为 https://api.openai.com/v1，再为该地址保存 API Key。")
        }
        if OpenAIChat.isOfficial(url), !OpenAIChat.isChatRoute(url) {
            return tr("OpenAI 文本聊天需要 HTTPS 和 /v1/chat/completions 路径。Base URL 可填写 https://api.openai.com/v1。")
        }
        return nil
    }

    var openAIModelIssue: String? {
        guard let url = try? HTTPTransport.endpoint(endpointURLString), OpenAIChat.isOfficial(url) else { return nil }
        return OpenAIChat.unsupportedModel(model)?.message
    }

    var chatRequestIssue: String? {
        if let issue = chatEndpointIssue { return issue }
        guard !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return tr("请先在供应商设置中填写模型名称。")
        }
        return openAIModelIssue
    }

    /// Only public, local settings. A keyless local server is a valid choice.
    var setupIssue: String? {
        if let issue = chatRequestIssue { return issue }
        if credential?.matches(endpointURLString) == false { return CredentialError.changedDestination.localizedDescription }
        return authorizationHeaderIssue
    }

    func setupIssue(for agent: AIAgent) -> String? {
        setupIssue ?? parameterIssue(for: agent)
    }
}

/// A snapshot of who can receive this input. New submissions and follow-ups
/// build a fresh plan so changes to the provider list take effect immediately.
struct ProviderQuery: Sendable {
    /// Cheap to recheck while focus changes. Construct request identities once,
    /// after the selection is ready and the destination is still current.
    struct Configuration: Equatable, Sendable {
        let agent: AIAgent
        let eligible: [AIServiceConfig]
        let mode: AIResultHandlingMode
        let concurrent: Int

        init(agent: AIAgent, services: [AIServiceConfig], mode: AIResultHandlingMode,
             compare: Bool, maximumConcurrent: Int) {
            self.agent = agent
            eligible = services.filter { $0.isEnabled && agent.isServiceIncluded($0.id) }
            self.mode = mode
            // Auto-write modes must never turn into a race between providers.
            concurrent = mode == .showFloatingPanel && compare ? min(max(2, maximumConcurrent), 4) : 1
        }

        // Allow a usable fallback to run even if the first service is incomplete.
        var setupIssue: String? {
            guard let first = eligible.first else { return tr("当前 Agent 未选用任何已启用的供应商，请在 Agent 页检查配置") }
            guard let issue = first.setupIssue(for: agent) else { return nil }
            return eligible.dropFirst().contains(where: { $0.setupIssue(for: agent) == nil }) ? nil : issue
        }
    }

    enum Progress: Sendable {
        case started
        case preview(String)
        case finished(AIServiceParallelResult, count: Int)
    }

    typealias Observer = @MainActor @Sendable (Int, Progress) -> Void
    typealias Request = @Sendable (
        AIServiceConfig, String, AIAgent, @escaping OpenAICompatibleService.Preview
    ) async throws -> AIServiceExecutionResult

    // A request can retain its preview beyond completion. Keep the active
    // rows on the same actor as the observer, with one owner per query.
    @MainActor
    private final class PreviewRelay {
        private let observer: Observer
        private var active = Set<Int>()

        init(_ observer: @escaping Observer) { self.observer = observer }

        func open(_ index: Int) -> OpenAICompatibleService.Preview {
            active.insert(index)
            return { [weak self] partial in
                guard !Task.isCancelled, let self, self.active.contains(index) else { return }
                self.observer(index, .preview(partial))
            }
        }

        func close(_ index: Int) { active.remove(index) }
        func closeAll() { active.removeAll() }
    }

    private struct Reply: Sendable {
        let index: Int
        let result: Result<AIServiceExecutionResult, Error>
    }

    let agent: AIAgent
    let services: [AIServiceConfig]
    let duplicateCount: Int
    let limit: Int
    var compares: Bool { limit > 1 }

    init(agent: AIAgent, services: [AIServiceConfig], mode: AIResultHandlingMode,
         compare: Bool, maximumConcurrent: Int) {
        self.init(.init(agent: agent, services: services, mode: mode, compare: compare, maximumConcurrent: maximumConcurrent))
    }

    init(_ configuration: Configuration) {
        let agent = configuration.agent
        self.agent = agent
        let eligible = configuration.eligible
        var seen = Set<OpenAICompatibleService.RequestIdentity>()
        let distinct = eligible.count <= 1 ? eligible : eligible.filter { service in
            // Invalid configurations still deserve a visible error at execution.
            guard let identity = try? OpenAICompatibleService(config: service).requestIdentity(for: agent)
            else { return true }
            return seen.insert(identity).inserted
        }
        self.services = distinct
        duplicateCount = eligible.count - distinct.count
        limit = min(configuration.concurrent, distinct.count)
    }

    @MainActor
    func run(
        _ text: String,
        request: @escaping Request = { service, input, agent, preview in
            try await OpenAICompatibleService(config: service)
                .streamTransform(text: input, agent: agent, onUpdate: preview)
        },
        onUpdate: @escaping Observer = { _, _ in }
    ) async throws -> AIServiceExecutionBundle {
        try Task.checkCancellation()
        guard !services.isEmpty else { throw AIServiceError.noEnabledService }

        // A retained preview can arrive on an unrelated task while cancelled
        // requests are still draining. Check the query's own cancellation too.
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            try await runRequests(text, request: request) { index, progress in
                guard !cancelled.withLock({ $0 }) else { return }
                onUpdate(index, progress)
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    @MainActor
    private func runRequests(
        _ text: String, request: @escaping Request, onUpdate: @escaping Observer
    ) async throws -> AIServiceExecutionBundle {
        try await withThrowingTaskGroup(of: Reply.self) { group in
            var primary: AIServiceExecutionResult?
            var failure: Error?
            var ordered = [AIServiceParallelResult?](repeating: nil, count: services.count)
            var finished = 0
            var next = 0
            let previews = PreviewRelay(onUpdate)
            defer { previews.closeAll() }

            @MainActor func startNext() throws {
                try Task.checkCancellation()
                let index = next
                next += 1
                let service = services[index]
                onUpdate(index, .started)
                let preview = previews.open(index)
                group.addTask { [agent] in
                    try Task.checkCancellation()
                    do {
                        let result = try await request(service, text, agent, preview)
                        return Reply(index: index, result: .success(result))
                    } catch {
                        if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                            throw CancellationError()
                        }
                        return Reply(index: index, result: .failure(error))
                    }
                }
            }

            while next < limit { try startNext() }
            while let reply = try await group.next() {
                try Task.checkCancellation()
                // Retire this row before notifying the UI or starting a fallback.
                previews.close(reply.index)
                let row: AIServiceParallelResult
                switch reply.result {
                case .success(let result):
                    row = .init(service: services[reply.index], text: result.text,
                                errorMessage: nil, isPrimary: primary == nil)
                    if primary == nil { primary = result }
                case .failure(let error):
                    if !compares || failure == nil { failure = error }
                    row = .init(service: services[reply.index], text: nil,
                                errorMessage: error.localizedDescription, isPrimary: false)
                }
                ordered[reply.index] = row
                finished += 1
                onUpdate(reply.index, .finished(row, count: finished))
                try Task.checkCancellation()
                if !compares, let primary { return AIServiceExecutionBundle(primary: primary) }
                if next < services.count { try startNext() }
            }

            try Task.checkCancellation()
            guard let primary else { throw failure ?? AIServiceError.noEnabledService }
            return AIServiceExecutionBundle(primary: primary, parallelResults: ordered.compactMap { $0 })
        }
    }
}
