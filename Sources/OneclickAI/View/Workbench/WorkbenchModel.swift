import Foundation
import OneclickCore
import OneclickReview
import SwiftUI

@MainActor
final class WorkbenchModel: ObservableObject {
    enum Mode: String, CaseIterable { case local, compare, onDevice, agent }

    let comparison = DraftComparison()
    let reviewProgress = ReviewProgress()
    let inputEditor = NativeTextPane.Editor()
    @Published private(set) var waitingForComposition = false

    @Published private(set) var mode = Mode.local {
        willSet {
            guard mode != newValue, mode == .compare || newValue == .compare else { return }
            // SwiftUI can remove this editor a turn later. Until then a queued
            // key must not modify the draft we are leaving.
            let outgoing = mode == .compare ? [comparison.originalEditor, comparison.revisionEditor] : [inputEditor]
            for editor in outgoing {
                if let view = editor.view, let window = view.window, window.firstResponder === view {
                    window.makeFirstResponder(nil)
                }
            }
        }
    }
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
    private struct PreviousInput {
        let text: String
        let example: Bool
        var replacement: String
        let position: NativeTextPane.Editor.ReadingPosition?
    }
    @Published private var previousInput: PreviousInput?

    var tool: TextTool { steps[0] }
    var canRestore: Bool {
        guard let previousInput else { return false }
        return showingExample || WorkbenchText.equal(input, previousInput.replacement)
    }
    var isAIMode: Bool { mode == .agent || mode == .onDevice }
    var exceedsAgentLimit: Bool { isAIMode && inputCount == nil }
    var command: String { "oneclick " + steps.map(\.rawValue).joined(separator: " ") }
    var canRunOnDevice: Bool { mode == .onDevice && deviceStatus == .available }

    private let deviceModel: any DeviceTextModel
    private var task: Task<Void, Never>?
    private(set) var generation = 0
    private var statusCheck = 0

    init(deviceModel: any DeviceTextModel = AppleTextModel()) {
        self.deviceModel = deviceModel
        result = (try? tool.transform(input)) ?? ""
        let counts = WorkbenchText.Counts(characters: inputCount ?? 0, lines: nil)
        if let info = try? Self.summary(for: steps, from: input, to: result, counts: counts) {
            resultCount = info.count
            changeSummary = info.summary
        }
    }

    /// Marked text belongs to the input method until the user commits it.
    /// Do not submit an older string or discard the candidate during a switch.
    func readyForAction() -> Bool {
        for editor in [inputEditor, comparison.originalEditor, comparison.revisionEditor] where editor.isComposing {
            waitingForComposition = true
            editor.focus()
            return false
        }
        dismissCompositionHint()
        return true
    }

    func dismissCompositionHint() {
        if waitingForComposition { waitingForComposition = false }
    }

    func select(_ next: Mode) {
        guard mode != next, readyForAction() else { return }
        statusCheck += 1
        if next == .compare {
            // A last redraw of stale text during removal can erase the current
            // selection. Flush the host even if it is still waiting for a window.
            var root = inputEditor.view?.window?.contentView ?? inputEditor.view
            while root?.window == nil, let parent = root?.superview { root = parent }
            root?.layoutSubtreeIfNeeded()
            comparison.prepare(original: showingExample ? "" : input,
                               revision: !showingExample && hasCompletedResult ? result : "")
            stop()
            mode = .compare
            return
        }
        mode = next
        if next == .onDevice { deviceStatus = .checking }
        if showingExample { input = example }
        refresh()
    }

    enum OfflineDestination {
        case input(String)
        case tool(TextTool)
        case compare
        case drafts(original: String, revision: String)
    }

    private enum InputSource { case draft, example, review, formattedJSON }

    private func readyForImport() -> Bool {
        !isRunning && comparison.readingFile == nil && readyForAction()
    }

    private func showInput(_ text: String, source: InputSource) -> Bool {
        guard !text.isEmpty else { return false }
        mode = .local
        statusCheck += 1
        replaceInput(with: text, source: source)
        return true
    }

    /// Entry points from outside the workbench never cancel a request,
    /// overwrite marked text or race a pending file read.
    @discardableResult
    func openOffline(_ destination: OfflineDestination) -> Bool {
        guard readyForImport() else { return false }
        switch destination {
        case .input(let text):
            return showInput(text, source: .draft)
        case .tool(let action):
            if mode == .local {
                select(action)
            } else {
                steps = [action]
                select(.local)
            }
        case .compare:
            select(.compare)
        case let .drafts(original, revision):
            guard !original.isEmpty, !revision.isEmpty else { return false }
            comparison.replace(with: .init(original: original, revision: revision))
            select(.compare)
        }
        return true
    }

    // Partial output stays selectable, but whole-result actions require a successful finish.
    var hasCompletedResult: Bool {
        mode != .compare && !result.isEmpty && !isRunning && !isPreparing && !stopped && issue == nil
    }

    var hasCompletedChanges: Bool {
        hasCompletedResult && !WorkbenchText.equal(input, result)
    }

    func resultForCopy() -> String? {
        guard hasCompletedResult, readyForAction() else { return nil }
        return result
    }

    private var formattingInput: Bool {
        mode == .local && tool == .formatJSON && !showingExample
    }

    @discardableResult
    func useResultAsInput() -> Bool {
        guard hasCompletedChanges, readyForAction() else { return false }
        replaceInput(with: result, source: formattingInput ? .formattedJSON : .draft)
        return true
    }

    func reviewResult() -> ReviewProgress.Request? {
        guard hasCompletedChanges && DraftReview.supported(input, result), readyForAction() else { return nil }
        return reviewProgress.begin(version: generation, input: input, result: result,
                                    monospaced: mode == .local && tool == .formatJSON)
    }

    @discardableResult
    func acceptResult(_ text: String, from review: ReviewProgress.Request) -> Bool {
        guard generation == review.version, reviewProgress.isCurrent(review),
              hasCompletedChanges, !text.isEmpty, readyForAction() else { return false }
        let exactFormat = formattingInput && WorkbenchText.equal(text, result)
        replaceInput(with: text, source: exactFormat ? .formattedJSON : .review)
        return true
    }

    @discardableResult
    func acceptReview(_ text: String, from version: Int) -> Bool {
        guard mode == .compare, version == comparison.version,
              !WorkbenchText.equal(text, input), readyForImport() else { return false }
        return showInput(text, source: .review)
    }

    func select(_ action: TextTool) { setSteps([action]) }

    func setSteps(_ next: [TextTool]) {
        guard !next.isEmpty, next != steps, Set(next).count == next.count,
              next.count == 1 || !next.contains(.formatJSON), readyForAction() else { return }
        steps = next
        if showingExample { input = example }
        refresh()
    }

    func edit(_ text: String) {
        dismissCompositionHint()
        if WorkbenchText.equal(input, text) {
            // A whole-document paste is user input even when it matches the demo.
            guard showingExample, inputEditor.replacingAll else {
                // Retain the identical result and the previous draft restore point.
                if mode != .compare, inputEditor.replacingAllDirectly { reviewProgress.clearBookmark() }
                return
            }
        }
        // Tools and modes can change the displayed example. Native undo
        // returns to the example the user actually began editing.
        if showingExample { previousInput?.replacement = input }
        let typing = abs(text.utf8.count - input.utf8.count) < 1_024
        input = text
        showingExample = false
        refresh(debounce: typing)
    }

    func replaceInput(with text: String) {
        replaceInput(with: text, source: .draft)
    }

    private func replaceInput(with text: String, source: InputSource) {
        guard readyForAction() else { return }
        let isExample = source == .example
        let text = WorkbenchText.snapshot(text)
        // A repeated import must invalidate pending work without spending
        // the only undo point on another copy of the same document.
        let changed = !WorkbenchText.equal(input, text)
        if changed || (isExample && !showingExample) {
            let remember = source == .formattedJSON || source == .review
            let position = inputEditor.prepareReplacement(remembering: remember ? input : nil,
                                                          formattingAs: source == .formattedJSON ? text : nil)
            previousInput = PreviousInput(text: input, example: showingExample, replacement: text, position: position)
        } else if showingExample {
            // Switching tools may have changed the example since it was loaded.
            previousInput?.replacement = text
        }
        input = text
        showingExample = isExample
        refresh()
        // Install the accepted draft and its undo boundary before the next
        // native edit can publish the previous text back into the model.
        if changed { inputEditor.view?.window?.contentView?.layoutSubtreeIfNeeded() }
    }

    /// A macOS Service is an explicit import, never an instruction to submit or write back.
    @discardableResult
    func receiveSelection(_ text: String) -> Bool {
        openOffline(.input(text))
    }

    func restoreInput() {
        guard let previousInput, canRestore, readyForAction() else { return }
        inputEditor.prepareRestore(previousInput.position)
        self.previousInput = nil
        showingExample = previousInput.example
        input = previousInput.example ? example : previousInput.text
        refresh()
    }

    func useExample() {
        replaceInput(with: example, source: .example)
    }

    func refresh(debounce: Bool = false) {
        stop()
        result = ""
        resultCount = 0
        changeSummary = ""
        stopped = false
        issue = nil
        jsonIssue = nil
        if isAIMode && SelectionPreprocessor.exceedsAgentLimit(input) {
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
            do {
                let counts: WorkbenchText.Counts
                if deferred {
                    counts = try await Self.previewCounts(text)
                    guard let self, generation == self.generation else { return }
                    self.inputCount = counts.characters
                } else {
                    guard let count = self?.inputCount else { return }
                    counts = .init(characters: count, lines: nil)
                }
                let value = try await Self.localResult(steps, input: text, counts: counts)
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

    private nonisolated static func previewCounts(_ text: String) async throws -> WorkbenchText.Counts {
        try WorkbenchText.previewCounts(text)
    }

    private nonisolated static func localResult(
        _ steps: [TextTool], input: String, counts: WorkbenchText.Counts
    ) async throws -> (text: String, count: Int, summary: String) {
        let output = try TextPipeline(steps).apply(to: input)
        try Task.checkCancellation()
        let info = try summary(for: steps, from: input, to: output, counts: counts)
        return (output, info.count, info.summary)
    }

    private nonisolated static func summary(
        for steps: [TextTool], from input: String, to output: String, counts: WorkbenchText.Counts
    ) throws -> (count: Int, summary: String) {
        if WorkbenchText.equal(input, output) { return (counts.characters, tr("无需调整")) }
        let result = try WorkbenchText.previewCounts(output)
        if steps == [.cleanSpacing] {
            return (result.characters, tr("精简 \(max(0, counts.characters - result.characters)) 字符"))
        }
        let before = counts.lines ?? WorkbenchText.lineCount(input)
        try Task.checkCancellation()
        let after = result.lines ?? WorkbenchText.lineCount(output)
        if after == 1 { return (result.characters, tr("\(before) 行 → 1 行")) }
        return (result.characters, tr("\(before) 行 → \(after) 行"))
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

    // A producer can retain the callback after returning or failing.
    // Keep one actor-isolated session per request and no captured mutable local.
    @MainActor
    private final class PreviewSession {
        private var counter: WorkbenchText.StreamCount? = .init()
        private var isPublishing = false

        func deliver(_ text: String, to model: WorkbenchModel) {
            // @Published notifies observers synchronously before committing
            // the new value. Ignore callbacks nested inside either notification.
            guard counter != nil, !isPublishing else { return }
            isPublishing = true
            defer { isPublishing = false }
            let count = counter?.update(text, after: model.result)
            model.result = text
            if model.resultCount != count { model.resultCount = count }
        }

        func close() { counter = nil }
    }

    private func generate(
        _ operation: @escaping @Sendable (String, @escaping OpenAICompatibleService.Preview) async throws -> String
    ) {
        guard !isRunning, !exceedsAgentLimit, readyForAction() else { return }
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
            let previews = PreviewSession()
            do {
                let response = try await operation(prepared.text) { [weak self] preview in
                    guard let self, self.generation == generation, self.isRunning else { return }
                    previews.deliver(preview, to: self)
                }
                previews.close()
                try Task.checkCancellation()
                let count = await Self.characterCount(response)
                guard let self, self.generation == generation else { return }
                self.result = response
                self.resultCount = count
            } catch {
                previews.close()
                guard let self, self.generation == generation, !Task.isCancelled else { return }
                self.issue = error.localizedDescription
                self.stopped = !self.result.isEmpty
            }
        }
    }

    func stop() {
        generation += 1
        reviewProgress.invalidate()
        comparison.invalidateReview()
        task?.cancel()
        task = nil
        isPreparing = false
        if isRunning { stopped = true }
        isRunning = false
    }
}
