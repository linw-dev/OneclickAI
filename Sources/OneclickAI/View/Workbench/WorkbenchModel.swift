import Foundation
import SwiftUI

@MainActor
final class WorkbenchModel: ObservableObject {
    enum Mode: String, CaseIterable { case local, agent }

    @Published private(set) var mode = Mode.local
    @Published private(set) var tool = LocalTextAction.joinLines
    @Published private(set) var input = LocalTextAction.joinLines.example
    @Published private(set) var inputCount: Int? = LocalTextAction.joinLines.example.count
    @Published private(set) var result = ""
    @Published private(set) var resultCount = 0
    @Published private(set) var issue: String?
    @Published private(set) var isRunning = false
    @Published private(set) var isPreparing = false
    @Published private(set) var stopped = false
    @Published private(set) var showingExample = true
    @Published private(set) var changeSummary = ""
    @Published private var previousInput: (text: String, example: Bool)?

    var canRestore: Bool { previousInput != nil }
    var exceedsAgentLimit: Bool { mode == .agent && inputCount == nil }

    private var task: Task<Void, Never>?
    private var generation = 0

    init() {
        result = (try? tool.transform(input)) ?? ""
        resultCount = result.count
        changeSummary = Self.summary(for: tool, from: input, to: result)
    }

    func select(_ next: Mode) {
        guard mode != next else { return }
        mode = next
        if showingExample { input = example }
        refresh()
    }

    func select(_ action: LocalTextAction) {
        guard tool != action else { return }
        tool = action
        if showingExample { input = example }
        refresh()
    }

    func edit(_ text: String) {
        guard !input.utf8.elementsEqual(text.utf8) else { return }
        previousInput = nil
        input = text
        showingExample = false
        refresh()
    }

    func replaceInput(with text: String, isExample: Bool = false) {
        previousInput = (input, showingExample)
        input = text
        showingExample = isExample
        refresh()
    }

    func restoreInput() {
        guard let previousInput else { return }
        self.previousInput = nil
        showingExample = previousInput.example
        input = previousInput.example ? example : previousInput.text
        refresh()
    }

    func useExample() {
        replaceInput(with: example, isExample: true)
    }

    func refresh() {
        stop()
        result = ""
        resultCount = 0
        changeSummary = ""
        stopped = false
        issue = nil
        if mode == .agent && SelectionPreprocessor.exceedsAgentLimit(input) {
            inputCount = nil
            issue = SelectionPreprocessor.lengthWarning
            return
        }
        isPreparing = mode == .local && input.utf8.count > 4_096
        inputCount = isPreparing ? nil : input.count
        guard mode == .local, !input.isEmpty else { return }
        let generation = generation
        let text = input
        let tool = tool
        let deferred = isPreparing
        task = Task { [weak self] in
            if deferred { try? await Task.sleep(for: .milliseconds(100)) }
            guard !Task.isCancelled else { return }
            defer {
                if let self, self.generation == generation { self.isPreparing = false }
            }
            if deferred {
                let count = await Self.characterCount(text)
                guard let self, generation == self.generation else { return }
                self.inputCount = count
            }
            do {
                let value = try await Self.localResult(tool, input: text)
                guard let self, generation == self.generation else { return }
                self.result = value.text
                self.resultCount = value.count
                self.changeSummary = value.summary
            } catch {
                guard let self, generation == self.generation else { return }
                self.issue = error.localizedDescription
            }
        }
    }

    private nonisolated static func characterCount(_ text: String) async -> Int { text.count }

    private nonisolated static func localResult(
        _ tool: LocalTextAction, input: String
    ) async throws -> (text: String, count: Int, summary: String) {
        try Task.checkCancellation()
        let output = try tool.transform(input)
        try Task.checkCancellation()
        return (output, output.count, summary(for: tool, from: input, to: output))
    }

    private nonisolated static func summary(for tool: LocalTextAction, from input: String, to output: String) -> String {
        if input.utf8.elementsEqual(output.utf8) { return "无需调整" }
        func lines(_ text: String) -> Int {
            text.reduce(into: 1) { if $1.isNewline { $0 += 1 } }
        }
        switch tool {
        case .joinLines, .uniqueLines, .formatJSON:
            return "\(lines(input)) 行 → \(lines(output)) 行"
        case .cleanSpacing:
            return "精简 \(max(0, input.count - output.count)) 字符"
        }
    }

    private var example: String {
        mode == .local ? tool.example : "请在周五的设计评审之前，把最新原型发给大家。"
    }

    func run(agent: AIAgent, service: AIServiceConfig, session: URLSession? = nil) {
        guard mode == .agent, !isRunning, !exceedsAgentLimit,
              service.isEnabled, agent.isServiceIncluded(service.id) else { return }
        refresh()
        let prepared = SelectionPreprocessor().prepare(input)
        guard !prepared.shouldIgnore else {
            issue = prepared.ignoreReason
            return
        }
        let generation = generation
        isRunning = true
        let client = OpenAICompatibleService(config: service, session: session)
        task = Task { [weak self] in
            defer {
                if let self, self.generation == generation { self.isRunning = false }
            }
            do {
                let response = try await client.streamTransform(text: prepared.text, agent: agent) { [weak self] preview in
                    guard let self, self.generation == generation else { return }
                    self.result = preview
                    self.resultCount = preview.count
                }
                guard let self, self.generation == generation else { return }
                self.result = response.displayText
                self.resultCount = response.displayText.count
            } catch {
                guard let self, self.generation == generation, !Task.isCancelled else { return }
                self.issue = error.localizedDescription
            }
        }
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
        isPreparing = false
        if isRunning { stopped = true }
        isRunning = false
    }
}
