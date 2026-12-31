import AppKit

extension SelectionSnapshot {
    /// No accessibility object, clipboard fetch, or external application identity
    /// is carried over when the user types into the palette.
    static func manual(_ input: String) throws(SelectionPlan.Failure) -> Self {
        guard input.contains(where: { !$0.isWhitespace }) else {
            throw .init(tr("请输入需要处理的文字"))
        }
        return .init(
            application: .manualInput, rawText: input, fullText: input,
            processed: SelectionPreprocessor().prepare(input),
            focusedElement: nil, selectedRange: nil, selectionBounds: nil, insertionBounds: nil,
            capturedAt: Date(), autoSelectedMode: nil, isManualInput: true
        )
    }
}

extension FrontmostApplicationInfo {
    static var manualInput: Self {
        .init(displayName: tr("手动输入"), bundleIdentifier: Bundle.main.bundleIdentifier ?? "OneclickAI",
              processIdentifier: ProcessInfo.processInfo.processIdentifier)
    }
}

extension SelectionPlan {
    /// The target, provider list and effective write rule are frozen while the
    /// chooser is up. Re-resolve them before capturing text, including on paste.
    func prepared(expected: Self?, manual: Bool, instruction: String?) throws(Failure) -> Self {
        if let expected, expected != self {
            throw .init(tr("选区处理设置已更改，未发送文本。请重新操作。"))
        }
        guard manual || instruction != nil else { return self }
        let chosen: Action
        switch action {
        case .workflow(let workflow, _):
            guard instruction == nil else { throw .init(tr("临时指令仅适用于 AI 动作")) }
            chosen = .workflow(workflow, .showFloatingPanel)
        case .agent(let config):
            var agent = config.agent
            if let instruction { agent.systemPrompt = instruction }
            // A temporary instruction or a detached input must never opt an
            // automatic action into sending to more services in parallel.
            chosen = .agent(.init(agent: agent, services: config.eligible, mode: .showFloatingPanel,
                                  compare: config.concurrent > 1, maximumConcurrent: config.concurrent))
        }
        return .init(action: chosen, autoSelection: manual ? .disabled : autoSelection)
    }

    var output: AIResultHandlingMode {
        switch action {
        case .agent(let configuration): configuration.mode
        case .workflow(_, let mode): mode
        }
    }

    /// Show only recipient names and hosts. URLs may contain private paths
    /// or tokens. No header, body or credential lookup occurs here.
    var destination: String {
        switch action {
        case .agent(let config):
            let recipients = config.eligible.filter { $0.setupIssue(for: config.agent) == nil }
            let labels = recipients.map { service in
                URL(string: service.endpointURLString)?.host ?? service.displayName
            }
            return labels.joined(separator: ", ")
        case .workflow(let workflow, _):
            let host = URL(string: workflow.trimmedEndpointURL)?.host ?? tr("未配置")
            return workflow.httpMethod.rawValue + " " + host + (workflow.requiresFullText ? " · " + tr("全文") : "")
        }
    }
}

extension AIResultHandlingMode {
    func overridden(by action: Self?) -> Self { action ?? self }

    @MainActor func clipboardVersion() -> Int? {
        self == .copyResult ? PasteboardManager.shared.changeCount : nil
    }
}

extension PasteboardManager {
    /// Never overwrite something copied by the user while a request was in flight.
    func copyResult(_ text: String, ifUnchanged version: Int?) -> WriteBackOutcome {
        guard let version, !Task.isCancelled, text.contains(where: { !$0.isWhitespace }),
              changeCount == version, copy(text) else { return .notSent }
        return .confirmed
    }
}
