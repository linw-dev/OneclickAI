import AppKit
import Testing
@testable import OneclickAI

@MainActor
struct PanelTests {
    @Test func agentSwitcherDoesNotRequireShortcuts() {
        var agents = AIAgent.defaults
        agents[0].name = "   "
        agents[1].name = "  Proofread  "
        let options = ResultPanelAgentOption.options(for: agents + [agents[0]])
        #expect(options.map(\.id) == agents.map(\.id))
        #expect(options[0].name == tr("未命名 Agent"))
        #expect(options[1].name == "Proofread")
    }

    private func panel() -> ResultPanelState {
        let state = ResultPanelState()
        state.configureLoading(
            title: "翻译", subtitle: "Mock", summaryText: "private source", statusText: "Waiting",
            isPinned: false, actionLayout: .bottomBar, preferredWidth: 520, maxPanelHeight: 570
        )
        return state
    }

    @Test func liveRowsKeepTheLatestUTF8ForEquivalentSpellings() {
        // Cover both a length change and a same-length reordering of marks.
        for (first, last) in [("café", "cafe\u{301}"), ("e\u{315}\u{300}", "e\u{300}\u{315}")] {
            #expect(first == last && !first.utf8.elementsEqual(last.utf8))
            let state = panel()
            let id = UUID()
            for text in [first, last] {
                state.upsertServiceGroup(id: id, serviceName: "A", contentText: text, order: 0, isStreaming: true)
            }
            #expect(state.activeResultText.utf8.elementsEqual(last.utf8))
            state.keepPartialResult()
            #expect(state.activeActionText.utf8.elementsEqual(last.utf8))
        }
    }

    @Test func waitingRowsAreNeverActionable() {
        let state = panel()
        let id = UUID()
        state.upsertServiceGroup(id: id, serviceName: "A", contentText: "", order: 0, isStreaming: true)
        state.upsertServiceGroup(id: UUID(), serviceName: "B", contentText: "", isQueued: true, order: 1, isStreaming: true)
        state.upsertServiceGroup(id: UUID(), serviceName: "C", contentText: "failed", order: 2, isError: true)
        #expect(!state.actionsEnabled)
        #expect(state.activeActionText.isEmpty)
        var applied: String?
        state.onPrimaryAction = { applied = $0 }
        state.performPrimaryAction()
        #expect(applied == nil)
        state.toggleServiceGroupExpansion(id: id)
        state.upsertServiceGroup(id: id, serviceName: "A", contentText: "partial", order: 0, isStreaming: true)
        #expect(!state.expandedServiceGroupIDs.contains(id))
        #expect(state.actionsEnabled)
        state.onActionExecuted = { [weak state] in state?.keepPartialResult() }
        state.performPrimaryAction()
        #expect(applied == nil && state.phase == .loading)
        state.command(.stop)()
        state.performPrimaryAction()
        #expect(applied == "partial")
        #expect(state.phase == .completed)
        #expect(state.serviceGroups.count == 1)
        #expect(state.serviceGroups.first?.isStreaming == false)
        state.upsertServiceGroup(id: id, serviceName: "A", contentText: "late", order: 0, isStreaming: true)
        #expect(state.activeActionText == "partial")
        state.clearContent()
        #expect(state.activeActionText.isEmpty)
        #expect(state.text.isEmpty)
        #expect(state.onPrimaryAction == nil)
    }

    @Test func liveRowsPreserveWhitespaceAndGraphemeBoundaries() {
        let suffixes = ["", "\t\r\n\u{0b}\u{0c}", "\u{a0}\u{3000}", "\u{301}", " \u{301}",
                        "\r\n中", "\u{feff}", "\u{0}", "\u{200d}", "🌊"]
        for length in [0, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 4096] {
            let prefix = String(repeating: " ", count: length)
            for suffix in suffixes {
                let text = prefix + suffix
                let row = ResultPanelServiceGroup(serviceName: "A", contentText: text, isStreaming: true)
                let expected = text.contains { !$0.isWhitespace }
                #expect(row.hasOutput == expected)
                #expect(row.contentText.utf8.elementsEqual(text.utf8))
            }
        }
    }

    @Test func customWorkflowKeepsDisplayAndWriteBackSeparate() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let state = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
        state.upsertServiceGroup(id: UUID(), serviceName: "A", contentText: "Preview", order: 0, isPrimary: true)
        state.apply(snapshot: .init(
            title: "Show", subtitle: "A", text: "Display", actionText: "  Write back\n",
            statusText: "Ready", statusSymbol: "checkmark", primaryActionTitle: "Apply",
            secondaryActionTitle: nil, onSecondaryAction: nil, onClose: {}
        ))
        #expect(state.activeResultText == "Display")
        #expect(state.activeActionText == "  Write back\n")
        #expect(state.serviceGroups.isEmpty)
        state.copyActiveResult()
        #expect(state.copyTitle == tr("已复制"))
        #expect(board.string(forType: .string) == "Display")
        state.actionText = ""
        #expect(state.activeActionText.isEmpty)
        #expect(!state.actionsEnabled && state.canCopy)
        state.clearContent()
        #expect(state.copyTitle == tr("复制") && !state.canCopy)
    }

    @Test func primaryAdoptionAndStaleCallbacks() {
        let state = panel()
        let first = ResultPanelServiceGroup(serviceName: "Slow", contentText: "One")
        let second = ResultPanelServiceGroup(serviceName: "Fast", contentText: "Two", isPrimary: true)
        let failed = ResultPanelServiceGroup(serviceName: "Failed", contentText: "error", isError: true)
        var submitted = [String]()
        state.apply(snapshot: .init(
            title: "Compare", subtitle: "Two", text: "Two", statusText: "Ready",
            statusSymbol: "checkmark", inlinePromptPlaceholder: "Revise",
            onInlinePromptSubmit: { submitted = [$0, $1] },
            primaryActionTitle: "Apply", secondaryActionTitle: nil, onSecondaryAction: nil,
            onClose: {}, serviceGroups: [first, second, failed]
        ))
        #expect(state.activeActionText == "Two")
        state.adoptServiceGroup(id: first.id)
        #expect(state.activeActionText == "One")
        #expect(state.serviceGroups.first?.id == first.id)
        state.adoptServiceGroup(id: failed.id)
        state.inlinePromptText = "  revise  "
        state.submitInlinePrompt()
        #expect(submitted == ["revise", "One"] && state.inlinePromptText.isEmpty)
        state.updateLoading(statusText: "late preview")
        #expect(state.phase == .completed)
        #expect(state.statusText == "Ready")
        state.clearContent()
    }

    @Test func manualCommandsMatchTheirLabels() {
        #expect(AIResultHandlingMode.showFloatingPanel.manualActions.secondary == .appendAfterSelection)
        #expect(AIResultHandlingMode.showFloatingPanel.manualActions.primary == .replaceSelection)
        #expect(AIResultHandlingMode.appendAfterSelection.manualActions.secondary == .replaceSelection)
        #expect(AIResultHandlingMode.replaceSelection.manualActions.secondary == .appendAfterSelection)
    }
}
