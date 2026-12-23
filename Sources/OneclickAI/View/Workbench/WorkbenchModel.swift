import Foundation
import OneclickCore
import SwiftUI

@MainActor
final class WorkbenchModel: ObservableObject {
    enum Mode: String, CaseIterable { case local, onDevice, agent }

    @Published private(set) var mode = Mode.local
    @Published private(set) var steps: [TextTool] = [.joinLines]
    @Published private(set) var input = TextTool.joinLines.example
    @Published private(set) var inputCount: Int? = TextTool.joinLines.example.count
    @Published private(set) var result = ""
    @Published private(set) var resultCount: Int? = 0
    @Published private(set) var issue: String?
    @Published private(set) var jsonIssue: JSONIssue?
    @Published private(set) var isRunning = false
    @Published private(set) var isPreparing = false
    @Published private(set) var stopped = false
    @Published private(set) var showingExample = true
    @Published private(set) var changeSummary = ""
    @Published private(set) var deviceStatus = DeviceModelStatus.checking
    @Published private var previousInput: (text: String, example: Bool)?

    var tool: TextTool { steps[0] }
    var canRestore: Bool { previousInput != nil }
    var exceedsAgentLimit: Bool { mode != .local && inputCount == nil }
    var command: String { "oneclick " + steps.map(\.rawValue).joined(separator: " ") }
    var canRunOnDevice: Bool { mode == .onDevice && deviceStatus == .available }

    private let deviceModel: any DeviceTextModel
    private var task: Task<Void, Never>?
    private var generation = 0
    private var statusCheck = 0

    init(deviceModel: any DeviceTextModel = AppleTextModel()) {
        self.deviceModel = deviceModel
        result = (try? tool.transform(input)) ?? ""
        let count = result.count
        resultCount = count
        changeSummary = Self.summary(for: steps, from: input, to: result, inputCount: inputCount ?? 0, resultCount: count)
    }

    func select(_ next: Mode) {
        guard mode != next else { return }
        mode = next
        statusCheck += 1
        if next == .onDevice { deviceStatus = .checking }
        if showingExample { input = example }
        refresh()
    }

    func select(_ action: TextTool) { setSteps([action]) }

    func setSteps(_ next: [TextTool]) {
        guard !next.isEmpty, next != steps, Set(next).count == next.count else { return }
        steps = next
        if showingExample { input = example }
        refresh()
    }

    func edit(_ text: String) {
        guard !input.utf8.elementsEqual(text.utf8) else { return }
        let typing = abs(text.utf8.count - input.utf8.count) < 1_024
        previousInput = nil
        input = text
        showingExample = false
        refresh(debounce: typing)
    }

    func replaceInput(with text: String, isExample: Bool = false) {
        previousInput = (input, showingExample)
        input = text
        showingExample = isExample
        refresh()
    }

    /// A macOS Service is an explicit import, never an instruction to submit or write back.
    func receiveSelection(_ text: String) {
        guard !text.isEmpty else { return }
        mode = .local
        statusCheck += 1
        replaceInput(with: text)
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

    func refresh(debounce: Bool = false) {
        stop()
        result = ""
        resultCount = 0
        changeSummary = ""
        stopped = false
        issue = nil
        jsonIssue = nil
        if mode != .local && SelectionPreprocessor.exceedsAgentLimit(input) {
            inputCount = nil
            issue = SelectionPreprocessor.lengthWarning
            return
        }
        isPreparing = mode == .local && input.utf8.count > 4_096
        inputCount = isPreparing ? nil : input.count
        guard mode == .local, !input.isEmpty else { return }
        let generation = generation
        let text = input
        let steps = steps
        let deferred = isPreparing
        task = Task { [weak self] in
            // Coalesce keystrokes on long documents. A paste or an explicit
            // tool change can start immediately without an artificial delay.
            if deferred && debounce { try? await Task.sleep(for: .milliseconds(80)) }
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
                guard let count = self?.inputCount else { return }
                let value = try await Self.localResult(steps, input: text, count: count)
                guard let self, generation == self.generation else { return }
                self.result = value.text
                self.resultCount = value.count
                self.changeSummary = value.summary
            } catch {
                guard let self, generation == self.generation else { return }
                self.jsonIssue = error as? JSONIssue
                self.issue = self.jsonIssue?.userMessage ?? error.localizedDescription
            }
        }
    }

    private nonisolated static func characterCount(_ text: String) async -> Int { text.count }

    private nonisolated static func localResult(
        _ steps: [TextTool], input: String, count: Int
    ) async throws -> (text: String, count: Int, summary: String) {
        let output = try TextPipeline(steps).apply(to: input)
        try Task.checkCancellation()
        let resultCount = output.count
        let summary = summary(for: steps, from: input, to: output, inputCount: count, resultCount: resultCount)
        return (output, resultCount, summary)
    }

    private nonisolated static func summary(
        for steps: [TextTool], from input: String, to output: String, inputCount: Int, resultCount: Int
    ) -> String {
        if input.utf8.elementsEqual(output.utf8) { return tr("无需调整") }
        if steps == [.cleanSpacing] { return tr("精简 \(max(0, inputCount - resultCount)) 字符") }
        func lines(_ text: String) -> Int { text.reduce(into: 1) { if $1.isNewline { $0 += 1 } } }
        return tr("\(lines(input)) 行 → \(lines(output)) 行")
    }

    private var example: String {
        if mode == .agent {
            // Give the default Translate Agent a sentence in the other language.
            return InterfaceLanguage.current == .english
                ? tr("请于周五评审前，把最新原型发给团队。")
                : "Please share the latest prototype with the team before Friday’s design review."
        }
        if mode == .onDevice { return tr("请在周五的设计评审之前，把最新原型发给大家。") }
        if steps.contains(.formatJSON) { return TextTool.formatJSON.example }
        if steps.contains(.uniqueLines) && steps.contains(.cleanSpacing) {
            return "  Product    review\nProduct review\n  Draft    notes  \nDesign   feedback\nDraft notes"
        }
        return tool.example
    }

    func checkDeviceModel() async {
        guard mode == .onDevice, !isRunning else { return }
        statusCheck += 1
        let check = statusCheck
        deviceStatus = .checking
        let status = await deviceModel.status()
        guard !Task.isCancelled, check == statusCheck, mode == .onDevice else { return }
        deviceStatus = status
    }

    func runOnDevice(agent: AIAgent) {
        guard canRunOnDevice else { return }
        let deviceModel = deviceModel
        generate { input, preview in
            try await deviceModel.generate(text: input, agent: agent, onPreview: preview)
        }
    }

    func run(agent: AIAgent, service: AIServiceConfig, session: URLSession? = nil) {
        guard mode == .agent, service.isEnabled, agent.isServiceIncluded(service.id) else { return }
        let client = OpenAICompatibleService(config: service, session: session)
        generate { input, preview in
            try await client.streamTransform(text: input, agent: agent, onUpdate: preview).displayText
        }
    }

    private func generate(
        _ operation: @escaping @Sendable (String, @escaping OpenAICompatibleService.Preview) async throws -> String
    ) {
        guard !isRunning, !exceedsAgentLimit else { return }
        refresh()
        let prepared = SelectionPreprocessor().prepare(input)
        guard !prepared.shouldIgnore else {
            issue = prepared.ignoreReason
            return
        }
        let generation = generation
        isRunning = true
        task = Task { [weak self] in
            defer {
                if let self, self.generation == generation { self.isRunning = false }
            }
            do {
                let response = try await operation(prepared.text) { [weak self] preview in
                    guard let self, self.generation == generation else { return }
                    self.result = preview
                    // Counting all graphemes on every update grows quadratically.
                    // Use byte progress during long streams and count the final text once.
                    self.resultCount = preview.utf8.count <= 8_192 ? preview.count : nil
                }
                try Task.checkCancellation()
                let count = await Self.characterCount(response)
                guard let self, self.generation == generation else { return }
                self.result = response
                self.resultCount = count
            } catch {
                guard let self, self.generation == generation, !Task.isCancelled else { return }
                self.issue = error.localizedDescription
                self.stopped = !self.result.isEmpty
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
