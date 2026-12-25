import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test func oldPanelCommandsCannotAffectOtherRequestsFieldsOrProviders() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    try #require(board.setString("Unchanged", forType: .string))
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    let first = ResultPanelServiceGroup(serviceName: "A", contentText: "First", isPrimary: true)
    let other = ResultPanelServiceGroup(serviceName: "B", contentText: "Second")
    var events: [String] = []
    var result = ResultPanelModel(
        title: "Rewrite", subtitle: "A", text: first.contentText, statusText: "Ready", statusSymbol: "sparkles",
        inlinePromptPlaceholder: "Refine", onInlinePromptSubmit: { events.append($0 + " " + $1) },
        primaryActionTitle: "Replace", onPrimaryAction: { events.append("Replace " + $0) },
        secondaryActionTitle: "Append", onSecondaryAction: { events.append("Append " + $0) },
        onCompare: { events.append("Compare " + $0) }, onClose: {}, serviceGroups: [first, other])
    panel.apply(snapshot: result)
    let buttons: [ResultPanelState.Command] = [.primary, .secondary, .copy, .compare, .submit, .adopt(other.id)]
    let old = buttons.map(panel.command)
    panel.apply(snapshot: result)
    panel.inlinePromptText = "Check"
    for run in old { run() }
    #expect(events.isEmpty && panel.activeResultText == "First" && panel.inlinePromptText == "Check")
    let controls = buttons.map(panel.command)
    panel.command(.adopt(other.id))()
    for run in controls { run() }
    #expect(events.isEmpty && panel.activeResultText == "Second" && board.string(forType: .string) == "Unchanged")
    for run in buttons.prefix(5).map(panel.command) { run() }
    #expect(events == ["Replace Second", "Append Second", "Compare Second", "Check Second"])
    #expect(board.string(forType: .string) == "Second")

    result.serviceGroups = []
    result.actionText = "Write-back"
    panel.apply(snapshot: result)
    let previous = buttons.map(panel.command)
    panel.preview(.writeBack)
    for run in previous { run() }
    #expect(events.count == 4 && board.string(forType: .string) == "Second")
    panel.command(.primary)()
    #expect(events.last == "Replace Write-back")
    panel.clearContent()
}

@MainActor
@Test func panelButtonsFollowNewTokensButNeverAnotherRequestToTheSameProvider() {
    let panel = ResultPanelState()
    let id = UUID()
    var written = [String](), stops = 0
    func begin() {
        panel.configureLoading(title: "A", subtitle: "Test", summaryText: "Example",
                               statusText: "Waiting", isPinned: false, actionLayout: .bottomBar,
                               preferredWidth: 480, maxPanelHeight: 520)
        panel.onPrimaryAction = { written.append($0) }
        panel.onActionExecuted = { [weak panel] in
            stops += 1
            panel?.keepPartialResult()
        }
        panel.upsertServiceGroup(id: id, serviceName: "Test", contentText: "Partial", order: 0, isStreaming: true)
    }
    begin()
    let staleWrite = panel.command(.primary), staleStop = panel.command(.stop)
    begin()
    staleWrite()
    staleStop()
    #expect(stops == 0 && written.isEmpty && panel.phase == .loading)
    let currentWrite = panel.command(.primary)
    panel.upsertServiceGroup(id: id, serviceName: "Test", contentText: "Partial text", order: 0, isStreaming: true)
    currentWrite()
    currentWrite()
    #expect(written == ["Partial text"] && stops == 1 && panel.phase == .completed)
    begin()
    panel.onActionExecuted = { [weak panel] in panel?.clearContent() }
    panel.command(.primary)()
    #expect(written == ["Partial text"])
}

@MainActor
@Test func unavailableProviderRowsCannotExposeTheSourceAsAResult() {
    let panel = ResultPanelState()
    var pending = ResultPanelServiceGroup(serviceName: "A", contentText: "Queued")
    pending.isQueued = true
    let failed = ResultPanelServiceGroup(serviceName: "B", contentText: "Unavailable", isError: true)
    let blank = ResultPanelServiceGroup(serviceName: "C", contentText: "\t\r\n\u{a0} ")
    panel.apply(snapshot: .init(
        title: "Rewrite", subtitle: "A", text: "Input", statusText: "Waiting", statusSymbol: "sparkles",
        primaryActionTitle: "Replace", onPrimaryAction: { _ in Issue.record("Unexpected output") },
        secondaryActionTitle: nil, onSecondaryAction: nil, onClose: {}, serviceGroups: [failed, pending, blank]))
    panel.command(.adopt(pending.id))()
    panel.command(.primary)()
    #expect(panel.activeResultText.isEmpty && panel.activeActionText.isEmpty)
    #expect(!panel.actionsEnabled && !panel.canCopy && panel.recentlyAdoptedGroupID == nil)
    panel.clearContent()
}

@MainActor
@Test func copiedFeedbackTracksOnlyTheCopiedCandidate() {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    let a = UUID(), b = UUID()
    panel.upsertServiceGroup(id: b, serviceName: "B", contentText: "draft", order: 1, isStreaming: true)
    panel.copyActiveResult()
    #expect(board.string(forType: .string) == "draft" && panel.copyTitle == tr("已复制"))

    panel.upsertServiceGroup(id: a, serviceName: "A", contentText: "", order: 0, isStreaming: true)
    #expect(panel.copyTitle == tr("已复制"))
    panel.upsertServiceGroup(id: b, serviceName: "B", contentText: "draft 2", order: 1, isStreaming: true)
    #expect(panel.copyTitle == tr("复制"))
    #expect(board.string(forType: .string) == "draft")
    panel.copyActiveResult()
    panel.upsertServiceGroup(id: a, serviceName: "A", contentText: "winner", order: 0, isPrimary: true)
    #expect(panel.activeResultText == "winner" && panel.copyTitle == tr("复制"))
    #expect(board.string(forType: .string) == "draft 2")
    panel.copyActiveResult()
    panel.upsertServiceGroup(id: b, serviceName: "B", contentText: "failed", order: 1, isError: true)
    #expect(panel.copyTitle == tr("已复制") && board.string(forType: .string) == "winner")
    panel.clearContent()
}

@MainActor
@Test func workflowLetsTheReaderInspectAndCopyEitherFieldWithoutChangingTheWriteBack() {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    let id = UUID()
    var written = [String]()
    panel.configureLoading(title: "Review", subtitle: "Local", summaryText: "Input",
                           statusText: "Working", isPinned: false, actionLayout: .bottomBar,
                           preferredWidth: 460, maxPanelHeight: 540)
    panel.upsertServiceGroup(id: id, serviceName: "Local", contentText: "", order: 0, isStreaming: true)
    panel.updateLoading(statusText: "Done")
    panel.preview(.writeBack)
    #expect(!panel.canCopy && !panel.actionsEnabled && panel.previewField == nil)

    let explanation = "Résumé"
    let body = "  Re\u{301}sume\u{301}\r\n☕️\n"
    var result = ResultPanelModel(title: "Review", subtitle: "Local", text: explanation, actionText: body,
                                  statusText: "Ready", statusSymbol: "sparkles", primaryActionTitle: "Replace",
                                  onPrimaryAction: { written.append($0) }, secondaryActionTitle: "Append",
                                  onSecondaryAction: { written.append($0) }, onClose: {})
    panel.apply(snapshot: result)
    #expect(panel.previewField == .display && panel.activeResultText == explanation)
    panel.performPrimaryAction()
    panel.copyActiveResult()
    #expect(board.string(forType: .string) == explanation && panel.copyTitle == tr("已复制"))
    panel.preview(.writeBack)
    #expect(panel.activeResultText.utf8.elementsEqual(body.utf8) && panel.copyTitle == tr("复制"))
    #expect(written.count == 1 && board.string(forType: .string) == explanation)
    panel.copyActiveResult()
    #expect(board.string(forType: .string)?.utf8.elementsEqual(body.utf8) == true)
    panel.performSecondaryAction()
    panel.preview(.display)
    #expect(written.count == 2 && written.allSatisfy { $0.utf8.elementsEqual(body.utf8) })
    #expect(panel.activeResultText == explanation && panel.activeActionText.utf8.elementsEqual(body.utf8))

    result.actionText = "Re\u{301}sume\u{301}"
    panel.apply(snapshot: result)
    #expect(panel.previewField == .display)
    panel.preview(.writeBack)
    result.actionText = explanation
    panel.apply(snapshot: result)
    panel.preview(.writeBack)
    #expect(panel.previewField == nil && panel.activeResultText.utf8.elementsEqual(explanation.utf8))
    result.actionText = body
    result.serviceGroups = [.init(serviceName: "A", contentText: "Group")]
    panel.apply(snapshot: result)
    #expect(panel.previewField == nil && panel.activeActionText == "Group")
    panel.clearContent()
    #expect(panel.previewField == nil && !panel.canCopy)
}

@MainActor
@Test func panelCompareOpensTheSelectedOutputWithoutWritingCopyingOrCallingAnAgent() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    try #require(board.setString("User clipboard", forType: .string))
    let stamp = board.changeCount
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    let workbench = WorkbenchModel()
    workbench.edit("Independent workbench draft")
    workbench.openOffline(.drafts(original: "A", revision: "B"))
    let first = ResultPanelServiceGroup(serviceName: "First", contentText: "One", isPrimary: true)
    let second = ResultPanelServiceGroup(serviceName: "Second", contentText: "Cafe\u{301}\r\n🌿")
    let original = "Original\r\n🌿"
    var exports = 0
    let panelModel = ResultPanelModel(
        title: "Rewrite", subtitle: "First", text: first.contentText, statusText: "Ready", statusSymbol: "sparkles",
        onAgentSelected: { _ in Issue.record("Unexpected agent") },
        onInlinePromptSubmit: { _, _ in Issue.record("Unexpected follow-up") },
        primaryActionTitle: "Replace", onPrimaryAction: { _ in Issue.record("Unexpected write") },
        secondaryActionTitle: "Append", onSecondaryAction: { _ in Issue.record("Unexpected append") },
        onCompare: { text in
            exports += 1
            #expect(workbench.openOffline(.drafts(original: original, revision: text)))
        },
        onClose: {}, serviceGroups: [first, second])
    panel.apply(snapshot: panelModel)
    #expect(panel.canCompare)
    let compareFirst = panel.command(.compare)
    panel.adoptServiceGroup(id: second.id)
    compareFirst()
    #expect(exports == 0)
    panel.command(.compare)()
    #expect(exports == 1 && workbench.mode == .compare)
    #expect(workbench.comparison.pair.original.utf8.elementsEqual(original.utf8))
    #expect(workbench.comparison.pair.revision.utf8.elementsEqual(second.contentText.utf8))
    #expect(!workbench.isRunning && workbench.input == "Independent workbench draft")
    workbench.comparison.undo()
    #expect(workbench.comparison.pair.original == "A" && workbench.comparison.pair.revision == "B")
    panel.apply(snapshot: panelModel)
    compareFirst()
    #expect(exports == 1 && board.changeCount == stamp)
    panel.clearContent()
    #expect(!panel.canCompare)
    workbench.stop()
}

@MainActor
@Test func panelCompareRequiresCompletedContentAndUsesWriteBackEvenWhenTheSummaryIsVisible() {
    let panel = ResultPanelState()
    let body = "  Café and tea\r\n"
    var exported = [String]()
    var snapshot = ResultPanelModel(
        title: "Workflow", subtitle: "Local", text: "Done", actionText: body,
        statusText: "Ready", statusSymbol: "sparkles", primaryActionTitle: "Replace",
        secondaryActionTitle: nil, onSecondaryAction: nil, onCompare: { exported.append($0) }, onClose: {})
    panel.apply(snapshot: snapshot)
    for field in [ResultPanelState.OutputField.display, .writeBack] {
        panel.preview(field)
        #expect(panel.canCompare)
        panel.command(.compare)()
    }
    #expect(exported.count == 2 && exported.allSatisfy { $0.utf8.elementsEqual(body.utf8) })
    snapshot.actionText = " "
    panel.apply(snapshot: snapshot)
    #expect(!panel.canCompare)
    snapshot.actionText = nil
    snapshot.serviceGroups = [.init(serviceName: "Failed", contentText: "Error", isError: true)]
    panel.apply(snapshot: snapshot)
    #expect(!panel.canCompare)
    panel.configureLoading(title: "Working", subtitle: "", summaryText: "Source",
                           statusText: "Working", isPinned: false, actionLayout: .bottomBar,
                           preferredWidth: 460, maxPanelHeight: 540)
    let id = UUID()
    panel.upsertServiceGroup(id: id, serviceName: "Preview", contentText: "live", order: 0, isStreaming: true)
    #expect(!panel.canCompare)
    panel.keepPartialResult()
    panel.command(.compare)()
    #expect(!panel.canCompare && exported.count == 2)
}

@MainActor
@Test func agentMenuCommandsStayWithTheirOriginalResult() {
    let panel = ResultPanelState()
    let first = UUID(), other = UUID()
    var requested = [UUID]()
    let result = ResultPanelModel(
        title: "Translate", subtitle: "A",
        agentOptions: [.init(id: first, name: "Translate"), .init(id: other, name: "Polish")],
        selectedAgentID: first, text: "Output", statusText: "Ready", statusSymbol: "sparkles",
        onAgentSelected: { requested.append($0) }, primaryActionTitle: "Replace",
        secondaryActionTitle: nil, onSecondaryAction: nil, onClose: {})
    panel.apply(snapshot: result)
    let oldMenu = panel.snapshotID
    panel.runAgent(first, from: oldMenu)
    panel.runAgent(UUID(), from: oldMenu)
    panel.apply(snapshot: result)
    panel.runAgent(other, from: oldMenu)
    #expect(requested.isEmpty)
    let currentMenu = panel.snapshotID
    panel.runAgent(other, from: currentMenu)
    #expect(requested == [other])
    panel.clearContent()
    panel.runAgent(other, from: currentMenu)
    #expect(requested == [other])
}

@MainActor
@Test func actionColumnHeightStaysFixedWhenCopyFeedbackAndLanguageChange() {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    panel.preferredWidth = 460
    for (replace, append) in [("Replace", "Append to original"), ("再次回填", "增添到原文后")] {
        panel.apply(snapshot: .init(title: "Review", subtitle: "A", text: "Text", statusText: "Ready",
                                   statusSymbol: "sparkles", primaryActionTitle: replace,
                                   onPrimaryAction: { _ in }, secondaryActionTitle: append,
                                   onSecondaryAction: { _ in }, onClose: {}))
        for edge in [ResultPanelActionRailEdge.leading, .trailing] {
            panel.setActionLayout(.followMouse, resolvedEdge: edge)
            let height = panel.preferredHeight()
            let rail = panel.actionRailHeight
            let offset = panel.preferredActionRailTopOffset(for: height)
            #expect(panel.usesSideRailLayout && rail + offset + ResultPanelState.actionRailBottomInset <= height)
            #expect(panel.actionRailSidebarWidth < panel.preferredWidth / 5)
            let width = panel.horizontalActionBarContentWidth
            panel.copyActiveResult()
            #expect(panel.actionRailHeight == rail && panel.preferredHeight() == height)
            panel.setActionLayout(.followMouse, resolvedEdge: .top)
            #expect(panel.horizontalActionBarContentWidth == width)
            #expect(panel.usesTopActionBarLayout && panel.horizontalActionBarContentWidth < panel.preferredWidth)
        }
        panel.clearContent()
    }
}

@MainActor
@Test func horizontalCopySlotFitsEveryStatusWithoutMovingWriteActions() {
    let width = ResultPanelState.horizontalCopyButtonWidth
    for title in [tr("复制"), tr("已复制"), tr("复制失败")] {
        func size(_ reserved: CGFloat?) -> CGSize {
            NSHostingView(rootView: ResultActionButton(title: title, inColumn: false, horizontalWidth: reserved,
                                                        enabled: true, action: {})).fittingSize
        }
        #expect(size(nil).width <= width)
        #expect(size(width) == CGSize(width: width, height: ResultPanelState.horizontalActionButtonHeight))
    }
}

@MainActor
@Test func panelReservesSpaceOnlyForNamedActionsWithHandlers() {
    let panel = ResultPanelState()
    let copyOnly = panel.horizontalActionBarContentWidth
    #expect(panel.actionRailHeight == ResultPanelState.actionRailButtonHeight)
    panel.primaryActionTitle = "Replace"
    panel.secondaryActionTitle = "Append"
    #expect(panel.horizontalActionBarContentWidth == copyOnly)
    panel.onSecondaryAction = { _ in }
    let withAppend = panel.horizontalActionBarContentWidth
    #expect(withAppend > copyOnly)
    panel.primaryActionTitle = "  "
    panel.onPrimaryAction = { _ in }
    #expect(panel.horizontalActionBarContentWidth == withAppend)
    panel.primaryActionTitle = "Replace"
    #expect(panel.horizontalActionBarContentWidth > withAppend)
}

@MainActor
@Test func stoppingRetainsTheChosenProviderAndAnyExplicitlyKeptDrafts() {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    let first = UUID(), second = UUID()
    panel.upsertServiceGroup(id: first, serviceName: "Slow", providerName: "A",
                             contentText: "draft", order: 0, isStreaming: true)
    panel.upsertServiceGroup(id: second, serviceName: "Fast", providerName: "B",
                             contentText: "complete", order: 1, isPrimary: true)
    panel.keepPartialResult()
    #expect(panel.subtitle == "Fast" && panel.providerName == "B")
    #expect(panel.activeActionText == "complete" && panel.activeServiceGroup?.keptPartial == false)
    panel.adoptServiceGroup(id: first)
    #expect(panel.activeServiceGroup?.keptPartial == true)
    #expect(panel.serviceGroups.allSatisfy { !$0.isStreaming })
    var appended: String?
    panel.onSecondaryAction = { appended = $0 }
    panel.performSecondaryAction()
    panel.copyActiveResult()
    #expect(appended == "draft" && board.string(forType: .string) == "draft")
    panel.clearContent()
}
