import AppKit
import SwiftUI

enum ResultPanelPhase: Equatable {
    case loading
    case completed
}

struct ResultPanelServiceGroup: Identifiable, Hashable {
    var id: UUID
    var serviceName: String
    var providerName: String?
    let contentText: String
    private let containsText: Bool
    var isPrimary: Bool
    var isError: Bool
    var isStreaming: Bool
    var isQueued = false
    var keptPartial = false

    var hasOutput: Bool {
        !isError && !isQueued && containsText
    }

    var displayText: String {
        if isQueued { return tr("排队中…") }
        return contentText.isEmpty ? (isError ? tr("请求失败") : tr("等待响应…")) : contentText
    }

    init(
        id: UUID = UUID(),
        serviceName: String,
        providerName: String? = nil,
        contentText: String,
        isPrimary: Bool = false,
        isError: Bool = false,
        isStreaming: Bool = false
    ) {
        self.id = id
        self.serviceName = serviceName
        self.providerName = providerName
        self.contentText = contentText
        // Multiple buttons and layout passes consult this immutable response.
        containsText = Self.containsNonWhitespace(contentText)
        self.isPrimary = isPrimary
        self.isError = isError
        self.isStreaming = isStreaming
    }

    private static func containsNonWhitespace(_ text: String) -> Bool {
        // Streaming can repeatedly publish a long blank prefix. Check ASCII blocks
        // first, then use Character.isWhitespace for the remaining text.
        let skipped = text.utf8.withContiguousStorageIfAvailable { bytes in
            var index = 0
            while bytes.count - index >= 16 {
                // Treat tab through carriage return as spaces. Any other byte
                // leaves at least one differing bit, even across multiple lanes.
                var differences: UInt8 = 0
                for lane in 0..<16 {
                    let byte = bytes[index + lane]
                    let normalized = (9...13).contains(byte) ? 0x20 : byte
                    differences |= normalized ^ 0x20
                }
                guard differences == 0 else { break }
                index += 16
            }
            while index < bytes.count, bytes[index] == 0x20 || (9...13).contains(bytes[index]) {
                index += 1
            }
            return index
        } ?? 0
        guard skipped > 0 else { return text.contains { !$0.isWhitespace } }
        guard skipped < text.utf8.count else { return false }

        // A following mark can belong to the last space. In that case, include
        // the space too. Only slice at a verified Character boundary.
        let index = text.utf8.index(text.startIndex, offsetBy: skipped)
        let start = String.Index(index, within: text)
            ?? String.Index(text.utf8.index(before: index), within: text)
            ?? text.startIndex
        return text[start...].contains { !$0.isWhitespace }
    }
}

struct ResultPanelAgentOption: Identifiable, Hashable {
    var id: UUID
    var name: String

    /// A menu or panel action does not require a registered shortcut.
    static func options(for agents: [AIAgent]) -> [Self] {
        var seen = Set<UUID>()
        return agents.compactMap { agent in
            guard seen.insert(agent.id).inserted else { return nil }
            let name = agent.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return Self(id: agent.id, name: name.isEmpty ? tr("未命名 Agent") : name)
        }
    }
}

struct ResultPanelModel {
    var title: String
    var subtitle: String
    var providerName: String? = nil
    var agentOptions: [ResultPanelAgentOption] = []
    var selectedAgentID: UUID? = nil
    var text: String
    var actionText: String? = nil
    var statusText: String
    var statusSymbol: String
    var writeBackOutcome: WriteBackOutcome? = nil
    var onAgentSelected: ((UUID) -> Void)? = nil
    var inlinePromptPlaceholder: String? = nil
    var onInlinePromptSubmit: ((String, String) -> Void)? = nil
    // Nil means a non-writing action, such as dismissing an error.
    var primaryWriteMode: AIResultHandlingMode? = nil
    var dockAction: ResultDockAction = .copy
    var primaryActionTitle: String
    var onPrimaryAction: ((String) -> Void)? = nil
    var secondaryActionTitle: String?
    var onSecondaryAction: ((String) -> Void)?
    var isPinned: Bool = false
    var onPinnedChange: ((Bool) -> Void)? = nil
    var onClose: () -> Void
    var serviceGroups: [ResultPanelServiceGroup] = []
}

enum ResultPanelActionRailEdge: Sendable {
    case leading
    case trailing
    case top
    case bottom
}

@MainActor
final class ResultPanelState: ObservableObject {
    enum OutputField { case display, writeBack }

    static let compactLoadingHeight: CGFloat = 62
    static let loadingExpandedMinimumHeight: CGFloat = 132
    static let completedMinimumHeight: CGFloat = 154
    static let panelVerticalEdgeInset: CGFloat = 8
    static let unifiedHorizontalEdgeInset: CGFloat = 4
    static let unifiedVerticalEdgeInset: CGFloat = 3
    static let completedVerticalEdgeInset: CGFloat = 7
    static let loadingHeaderVerticalInset: CGFloat = 3
    static let completedHeaderVerticalInset: CGFloat = 7
    static let leadingRailContentLeadingInset: CGFloat = 1
    static let groupedContentContainerInset: CGFloat = 0
    static let groupCardHorizontalInset: CGFloat = 4
    static let groupCardVerticalInset: CGFloat = 3
    static let topAccessoryRowHeight: CGFloat = 30
    static let writeBackRowHeight: CGFloat = 20
    static let topAccessoryCornerRadius: CGFloat = 10
    static let actionRailTopVisualOffset: CGFloat = 0
    static let actionRailTopInset: CGFloat = panelVerticalEdgeInset + actionRailTopVisualOffset
    static let actionRailBottomInset: CGFloat = panelVerticalEdgeInset
    static let outerPanelCornerRadius: CGFloat = 20
    static let contentContainerCornerRadius: CGFloat = 14
    static let groupCardCornerRadius: CGFloat = 12
    static let groupContentCornerRadius: CGFloat = 11
    static let completedStandaloneTextMinimumHeight: CGFloat = 48
    static let completedSummaryMinimumHeight: CGFloat = 36
    static let completedGroupMinimumTextHeight: CGFloat = 30
    static let completedStreamingGroupMinimumTextHeight: CGFloat = 34
    static let actionRailSidebarInset: CGFloat = 4
    static let actionRailButtonWidth: CGFloat = 80
    static let actionRailButtonHeight: CGFloat = 34
    static let actionRailButtonSpacing: CGFloat = 4
    static let actionRailVerticalPadding: CGFloat = actionRailTopInset + actionRailBottomInset
    static let horizontalActionBarHeight: CGFloat = 26
    static let horizontalActionBarVerticalInset: CGFloat = 0
    static let horizontalActionBarEdgeInset: CGFloat = 6
    static let horizontalActionBarHorizontalPadding: CGFloat = 3
    static let horizontalActionBarSpacing: CGFloat = 5
    static let horizontalActionButtonHeight: CGFloat = 26
    static let loadingActionRailVisualSafetyInset: CGFloat = 2
    static let completedActionRailVisualSafetyInset: CGFloat = 6
    static let actionRailDynamicAlignmentStartThreshold: CGFloat = 14
    static let actionRailDynamicAlignmentActivationRange: CGFloat = 140

    @Published var loadingMinimumHeight: CGFloat = 168
    @Published var phase: ResultPanelPhase = .loading
    @Published var isLoadingExpanded = true
    @Published var actionLayout: ResultWindowActionLayout = .bottomBar
    @Published var actionRailEdge: ResultPanelActionRailEdge = .leading
    @Published var actionBarPreferredCenterXFromLeading: CGFloat = 180
    @Published var title = ""
    @Published var subtitle = ""
    @Published var providerName = ""
    @Published var agentOptions: [ResultPanelAgentOption] = []
    @Published var selectedAgentID: UUID?
    @Published var text = ""
    @Published var actionText = ""
    @Published private(set) var previewField: OutputField?
    @Published var statusText = ""
    @Published var statusSymbol = "sparkles"
    @Published private(set) var writeBackOutcome: WriteBackOutcome?
    @Published var inlinePromptText = ""
    @Published var inlinePromptPlaceholder: String?
    @Published var keyboard = ResultKeyboardState()
    @Published var pendingWrite: WriteTarget?
    @Published private(set) var primaryWriteMode: AIResultHandlingMode?
    private(set) var dockAction: ResultDockAction = .copy
    @Published var primaryActionTitle = ""
    @Published var secondaryActionTitle: String?
    @Published var serviceGroups: [ResultPanelServiceGroup] = []
    @Published var expandedServiceGroupIDs: Set<UUID> = []
    @Published var isPinned = false
    @Published var recentlyAdoptedGroupID: UUID?
    @Published var scrollTargetGroupID: UUID?

    var onInlinePromptSubmit: ((String, String) -> Void)?
    var onAgentSelected: ((UUID) -> Void)?
    private(set) var snapshotID = UUID()
    var onPrimaryAction: ((String) -> Void)?
    var onSecondaryAction: ((String) -> Void)?
    var onPinnedChange: ((Bool) -> Void)?
    var onClose: () -> Void = {}
    var onActionExecuted: (() -> Void)?  // 当用户执行操作时调用，用于取消正在进行的请求

    var preferredWidth: CGFloat = 520
    var maxPanelHeight: CGFloat = 520
    private(set) var actionDock: ResultActionDock?
    var actionRailPreferredCenterYFromTop: CGFloat = 112

    private var serviceOrder: [UUID: Int] = [:]
    private var adoptionHighlightTask: Task<Void, Never>?
    private let clipboard: PasteboardManager
    private var copyTask: Task<Void, Never>?
    @Published private(set) var copyTitle = tr("复制")

    init(clipboard: PasteboardManager = .shared) {
        self.clipboard = clipboard
    }

    var canCopy: Bool {
        serviceGroups.isEmpty ? activeResultText.contains { !$0.isWhitespace } : activeServiceGroup != nil
    }

    private var expandsServiceGroupsByDefault: Bool {
        UserDefaultsStore.shared.bool(for: PreferenceKeys.resultWindowExpandGroupsByDefault, default: true)
    }

    var actionsEnabled: Bool {
        serviceGroups.isEmpty ? activeActionText.contains { !$0.isWhitespace } : activeServiceGroup != nil
    }

    var showsInlinePromptEditor: Bool {
        phase == .completed && inlinePromptPlaceholder != nil && onInlinePromptSubmit != nil
    }

    /// A native menu can outlive the result for which it was opened. Never
    /// run its command against a newer selection, even for the same Agent.
    func runAgent(_ id: UUID, from menuID: UUID) {
        guard phase == .completed, pendingWrite == nil, menuID == snapshotID, selectedAgentID != nil,
              selectedAgentID != id, agentOptions.contains(where: { $0.id == id }) else { return }
        onAgentSelected?(id)
    }

    /// A click schedules work for a later main-actor turn. Closing, replacing
    /// or adopting another result before that turn retires the pending request.
    @discardableResult
    func enqueueRequest(_ run: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let target = writeTarget
        return Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled, phase == .completed,
                  target == writeTarget, pendingWrite == nil else { return }
            await run()
        }
    }

    var activeServiceGroup: ResultPanelServiceGroup? {
        // Primary groups are sorted first, including after a manual adoption.
        serviceGroups.first(where: \.hasOutput)
    }

    var activeResultText: String {
        // The standalone text can still contain the input or a status message.
        if !serviceGroups.isEmpty { return activeServiceGroup?.contentText ?? "" }
        guard phase == .completed else { return "" }
        return previewField == .writeBack ? actionText : text
    }

    var activeActionText: String {
        if serviceGroups.isEmpty, phase == .completed { return actionText }
        return activeResultText
    }

    enum Command: Equatable {
        case primary, secondary, copy, submit, stop, pin, close, toggleField, adopt(UUID)
    }

    /// Tie each rendered button to its request, active provider and field.
    /// New tokens from the same stream are fine. A new result is not.
    func command(_ command: Command) -> () -> Void {
        let target = writeTarget
        let field = previewField, state = phase
        return { [weak self] in
            guard let self, target == writeTarget, state == phase, field == previewField else { return }
            switch command {
            case .primary: performPrimaryAction()
            case .secondary: performSecondaryAction()
            case .copy: copyActiveResult()
            case .submit:
                if showsInlinePromptEditor { submitInlinePrompt() }
            case .stop:
                if phase == .loading && actionsEnabled { onActionExecuted?() }
            case .pin:
                isPinned.toggle()
                onPinnedChange?(isPinned)
            case .close: onClose()
            case .toggleField:
                preview(previewField == .display ? .writeBack : .display)
            case .adopt(let id): adoptServiceGroup(id: id)
            }
        }
    }

    /// Copy follows the visible field. Replace and Append always use the
    /// workflow's write-back mapping, even when the display field is visible.
    func preview(_ field: OutputField) {
        guard let previewField, previewField != field else { return }
        resetCopyFeedback()
        self.previewField = field
    }

    var actionRailSidebarWidth: CGFloat { Self.actionRailButtonWidth + 2 * Self.actionRailSidebarInset }

    var primaryButtonTitle: String? { buttonTitle(primaryActionTitle, action: onPrimaryAction) }
    var secondaryButtonTitle: String? { buttonTitle(secondaryActionTitle, action: onSecondaryAction) }

    private func buttonTitle(_ title: String?, action: ((String) -> Void)?) -> String? {
        guard action != nil, let title, title.contains(where: { !$0.isWhitespace }) else { return nil }
        return title
    }

    var actionRailHeight: CGFloat {
        let count: CGFloat = 1 + (primaryButtonTitle == nil ? 0 : 1) + (secondaryButtonTitle == nil ? 0 : 1)
        return count * Self.actionRailButtonHeight + (count - 1) * Self.actionRailButtonSpacing
    }

    // A retry at the same point must not hit Append or Replace when feedback expires.
    var visibleCopyTitle: String {
        phase == .loading && copyTitle == tr("复制") ? tr("复制部分") : copyTitle
    }

    static let horizontalCopyButtonWidth = [tr("复制"), tr("已复制"), tr("复制失败"), tr("复制部分")]
        .map { estimatedHorizontalActionButtonWidth(for: $0, weight: .semibold) }.max() ?? 0

    // Match both stacks in ResultPanelView: Copy, optional secondary, optional primary.
    private var horizontalActionWidths: [CGFloat] {
        var widths = [Self.horizontalCopyButtonWidth]
        if let title = secondaryButtonTitle {
            widths.append(Self.estimatedHorizontalActionButtonWidth(for: title, weight: isProminent(.secondary) ? .semibold : .medium))
        }
        if let title = primaryButtonTitle {
            widths.append(Self.estimatedHorizontalActionButtonWidth(for: title, weight: isProminent(.primary) ? .semibold : .medium))
        }
        return widths
    }

    var horizontalActionBarContentWidth: CGFloat {
        let widths = horizontalActionWidths
        return widths.reduce(0, +) + Self.horizontalActionBarHorizontalPadding * 2
            + CGFloat(widths.count - 1) * Self.horizontalActionBarSpacing
    }

    var usesCompletedChromeMetrics: Bool {
        phase == .completed || (phase == .loading && !serviceGroups.isEmpty)
    }

    var usesSideRailLayout: Bool {
        guard let displayedActionEdge else { return false }
        return displayedActionEdge == .leading || displayedActionEdge == .trailing
    }

    var usesHorizontalActionBarLayout: Bool {
        guard let displayedActionEdge else { return false }
        return displayedActionEdge == .top || displayedActionEdge == .bottom
    }

    var usesTopActionBarLayout: Bool {
        displayedActionEdge == .top
    }

    var usesBottomActionBarLayout: Bool {
        displayedActionEdge == .bottom
    }

    var displayedActionEdge: ResultPanelActionRailEdge? {
        // 如果在 loading 阶段但有可用结果，也显示操作按钮
        let shouldShowActions = phase == .completed || (phase == .loading && actionsEnabled)

        switch actionLayout {
        case .leadingRail:
            return shouldShowActions ? .leading : nil
        case .bottomBar:
            return shouldShowActions ? .bottom : nil
        case .followMouse:
            return shouldShowActions ? actionRailEdge : nil
        }
    }

    var actionRailVisualSafetyInset: CGFloat {
        usesCompletedChromeMetrics ? Self.completedActionRailVisualSafetyInset : Self.loadingActionRailVisualSafetyInset
    }

    var actionRailRequiredVerticalPadding: CGFloat {
        Self.actionRailVerticalPadding + actionRailVisualSafetyInset * 2
    }

    // A provider may take the lead while loading without changing the snapshot.
    // Explicitly switching answers also retires commands from the old selection.
    struct WriteTarget: Equatable {
        let request: UUID
        let provider: UUID?
    }

    var writeTarget: WriteTarget {
        WriteTarget(request: snapshotID, provider: activeServiceGroup?.id)
    }

    // The prompt and workflow picker otherwise occupy the only status row.
    var extraWriteBackHeight: CGFloat {
        guard writeBackOutcome != nil, showsInlinePromptEditor || previewField != nil else { return 0 }
        return Self.writeBackRowHeight + 6  // Completed stack spacing
    }

    @discardableResult
    func reportWriteBack(_ outcome: WriteBackOutcome) -> WriteBackOutcome {
        guard phase == .completed else { return outcome }
        // A blocked retry cannot tell us what happened to an earlier write.
        // Keep the same warning in the panel, menu and short-lived hint.
        if outcome == .notSent, writeBackOutcome == .unconfirmed { return .unconfirmed }
        writeBackOutcome = outcome
        return outcome
    }

    var minPanelHeight: CGFloat {
        if phase == .loading {
            let loadingBaseMinimumHeight = usesCompletedChromeMetrics ? Self.completedMinimumHeight : loadingMinimumHeight
            let actionRailMinimumHeight = usesSideRailLayout
                ? actionRailHeight + actionRailRequiredVerticalPadding
                : 0
            let horizontalActionBarMinimumHeight = usesHorizontalActionBarLayout
                ? Self.horizontalActionBarHeight + Self.horizontalActionBarVerticalInset * 2 + Self.horizontalActionBarEdgeInset * 2
                : 0
            return isLoadingExpanded
                ? max(loadingBaseMinimumHeight, actionRailMinimumHeight, horizontalActionBarMinimumHeight)
                : Self.compactLoadingHeight
        }

        let actionRailMinimumHeight = usesSideRailLayout
            ? actionRailHeight + actionRailRequiredVerticalPadding
            : 0
        let horizontalActionBarMinimumHeight = usesHorizontalActionBarLayout
            ? Self.horizontalActionBarHeight + Self.horizontalActionBarVerticalInset * 2 + Self.horizontalActionBarEdgeInset * 2
            : 0
        return max(Self.completedMinimumHeight + extraWriteBackHeight, actionRailMinimumHeight, horizontalActionBarMinimumHeight)
    }

    var headerTopInset: CGFloat {
        if phase == .loading && !isLoadingExpanded {
            return 3
        }
        return usesTopActionBarLayout
            ? (usesCompletedChromeMetrics ? 3 : 2)
            : (usesCompletedChromeMetrics ? 6 : 3)
    }

    var headerBottomInset: CGFloat {
        usesCompletedChromeMetrics ? 0 : 1
    }

    var mainContentTopInset: CGFloat {
        usesCompletedChromeMetrics ? 3 : 2
    }

    func clearContent() {
        snapshotID = UUID()
        pendingWrite = nil
        keyboard = ResultKeyboardState()
        primaryWriteMode = nil
        dockAction = .copy
        clearAdoptionState()
        previewField = nil
        writeBackOutcome = nil
        phase = .loading
        text = ""
        actionText = ""
        inlinePromptText = ""
        serviceGroups = []
        expandedServiceGroupIDs = []
        serviceOrder = [:]
        onPrimaryAction = nil
        onSecondaryAction = nil
        resetCopyFeedback()
        onInlinePromptSubmit = nil
        onAgentSelected = nil
        onPinnedChange = nil
        onClose = {}
        actionDock = nil
    }

    func configureLoading(
        title: String,
        subtitle: String,
        providerName: String? = nil,
        summaryText: String,
        statusText: String,
        isPinned: Bool,
        actionLayout: ResultWindowActionLayout,
        primaryWriteMode: AIResultHandlingMode? = nil,
        dockAction: ResultDockAction = .copy,
        primaryActionTitle: String? = nil,
        secondaryActionTitle: String? = nil,
        preferredWidth: CGFloat,
        maxPanelHeight: CGFloat,
        minimumHeight: CGFloat = ResultPanelState.loadingExpandedMinimumHeight,
        startCollapsed: Bool = false
    ) {
        snapshotID = UUID()
        previewField = nil
        writeBackOutcome = nil
        phase = .loading
        isLoadingExpanded = !startCollapsed
        self.actionLayout = actionLayout
        self.title = title
        self.subtitle = subtitle
        self.providerName = providerName ?? ""
        agentOptions = []
        selectedAgentID = nil
        text = summaryText
        actionText = summaryText
        self.statusText = statusText
        statusSymbol = "sparkles"
        inlinePromptText = ""
        inlinePromptPlaceholder = nil
        pendingWrite = nil
        keyboard.resetNavigation()
        self.primaryWriteMode = primaryWriteMode
        self.dockAction = dockAction
        self.primaryActionTitle = primaryActionTitle ?? ""
        self.secondaryActionTitle = secondaryActionTitle
        serviceGroups = []
        expandedServiceGroupIDs = []
        serviceOrder = [:]
        clearAdoptionState()
        self.isPinned = isPinned
        self.preferredWidth = preferredWidth
        self.maxPanelHeight = maxPanelHeight
        loadingMinimumHeight = minimumHeight
        onAgentSelected = nil
        onInlinePromptSubmit = nil
        onPrimaryAction = nil
        onSecondaryAction = nil
        resetCopyFeedback()
    }

    func updateLoading(statusText: String, summaryText: String? = nil) {
        guard phase == .loading else { return }
        if self.statusText != statusText { self.statusText = statusText }
        if let summaryText, text != summaryText { text = summaryText }
    }

    func expandLoadingLayout() {
        guard phase == .loading else { return }
        isLoadingExpanded = true
    }

    func upsertServiceGroup(
        id: UUID,
        serviceName: String,
        providerName: String? = nil,
        contentText: String,
        isQueued: Bool = false,
        order: Int,
        isPrimary: Bool = false,
        isError: Bool = false,
        isStreaming: Bool = false
    ) {
        guard phase == .loading else { return }
        var next = ResultPanelServiceGroup(
            id: id, serviceName: serviceName, providerName: providerName,
            contentText: contentText, isPrimary: isPrimary, isError: isError, isStreaming: isStreaming
        )
        next.isQueued = isQueued
        let copiedID = copyTask == nil ? nil : activeServiceGroup?.id
        let previousOrder = serviceOrder.updateValue(order, forKey: id)
        if let index = serviceGroups.firstIndex(where: { $0.id == id }) {
            let previous = serviceGroups[index]
            // Growing non-ASCII strings can compare the whole shared prefix.
            // Check exact bytes first, including canonically equivalent edits.
            if previousOrder == order, TextSnapshot.equal(previous.contentText, contentText),
               previous == next { return }
            serviceGroups[index] = next
            if previous.isPrimary != isPrimary || previousOrder != order { sortGroups() }
        } else {
            let needsSort = isPrimary || serviceGroups.last.map { (serviceOrder[$0.id] ?? 0) > order } == true
            serviceGroups.append(next)
            expandedServiceGroupIDs.insert(id)
            if needsSort { sortGroups() }
        }
        // Only acknowledge the snapshot actually copied. Another provider may
        // finish first and become the new target while the stream is still open.
        if let copiedID, copiedID == id || copiedID != activeServiceGroup?.id {
            resetCopyFeedback()
        }
    }

    func keepPartialResult() {
        guard phase == .loading, let active = activeServiceGroup else { return }
        phase = .completed
        serviceGroups = serviceGroups.filter(\.hasOutput).map {
            var group = $0
            group.keptPartial = group.isStreaming
            group.isStreaming = false
            group.isPrimary = group.id == active.id
            return group
        }
        syncPrimaryMetadataFromActiveGroup()
        actionText = active.contentText
        statusText = tr("已停止，保留当前结果")
        statusSymbol = "stop.circle"
        sanitizeExpandedServiceGroups()
    }

    func apply(snapshot: ResultPanelModel) {
        snapshotID = UUID()
        phase = .completed
        isLoadingExpanded = true
        title = snapshot.title
        subtitle = snapshot.subtitle
        providerName = snapshot.providerName ?? ""
        agentOptions = snapshot.agentOptions
        selectedAgentID = snapshot.selectedAgentID
        text = snapshot.text
        actionText = snapshot.actionText ?? snapshot.text
        previewField = snapshot.serviceGroups.isEmpty && !actionText.isEmpty && !TextSnapshot.equal(text, actionText)
            ? .display : nil
        statusText = snapshot.statusText
        statusSymbol = snapshot.statusSymbol
        writeBackOutcome = snapshot.writeBackOutcome
        onAgentSelected = snapshot.onAgentSelected
        inlinePromptText = ""
        inlinePromptPlaceholder = snapshot.inlinePromptPlaceholder
        onInlinePromptSubmit = snapshot.onInlinePromptSubmit
        pendingWrite = nil
        keyboard.resetNavigation()
        primaryWriteMode = snapshot.primaryWriteMode
        dockAction = snapshot.dockAction
        primaryActionTitle = snapshot.primaryActionTitle
        secondaryActionTitle = snapshot.secondaryActionTitle
        onPrimaryAction = snapshot.onPrimaryAction
        onSecondaryAction = snapshot.onSecondaryAction
        resetCopyFeedback()
        onPinnedChange = snapshot.onPinnedChange
        onClose = snapshot.onClose
        isPinned = snapshot.isPinned
        clearAdoptionState()

        // A final response is authoritative, even when a failed request has no groups.
        serviceOrder = Dictionary(snapshot.serviceGroups.enumerated().map { ($1.id, $0) }, uniquingKeysWith: min)
        serviceGroups = snapshot.serviceGroups
        if serviceGroups.count > 1 { sortGroups() }
        applyCompletedGroupExpansionPreference()
        sanitizeExpandedServiceGroups()
        syncPrimaryMetadataFromActiveGroup()
    }

    func setActionLayout(_ layout: ResultWindowActionLayout, resolvedEdge: ResultPanelActionRailEdge = .leading) {
        actionDock = nil
        actionLayout = layout
        actionRailEdge = layout == .followMouse ? resolvedEdge : .leading
    }

    func setActionLayout(
        _ layout: ResultWindowActionLayout,
        panelFrame: CGRect,
        visibleFrame: CGRect,
        mouseLocation: CGPoint
    ) {
        guard layout == .followMouse else {
            setActionLayout(layout)
            actionBarPreferredCenterXFromLeading = min(max(mouseLocation.x - panelFrame.minX, 0), panelFrame.width)
            actionRailPreferredCenterYFromTop = panelFrame.maxY - mouseLocation.y
            return
        }
        let widths = horizontalActionWidths
        let index = switch preferredDockCommand {
        case .primary where primaryButtonTitle != nil: widths.count - 1
        case .secondary where secondaryButtonTitle != nil: 1
        default: 0
        }
        let dock = ResultActionDock(frame: panelFrame, visibleFrame: visibleFrame, pointer: mouseLocation,
                                    widths: widths, preferredIndex: index)
        actionDock = dock
        actionLayout = layout
        actionRailEdge = dock.edge
    }

    func preferredHorizontalActionBarLeadingOffset(for containerWidth: CGFloat, contentWidth: CGFloat) -> CGFloat {
        let safeInset = Self.unifiedHorizontalEdgeInset
        if let actionDock {
            return max(safeInset, min(actionDock.barLeading, containerWidth - contentWidth - safeInset))
        }
        let halfWidth = contentWidth * 0.5
        let clampedCenter = min(
            max(actionBarPreferredCenterXFromLeading, safeInset + halfWidth),
            max(safeInset + halfWidth, containerWidth - safeInset - halfWidth)
        )
        return clampedCenter - halfWidth
    }

    func submitInlinePrompt() {
        let trimmed = inlinePromptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, pendingWrite == nil else { return }
        onInlinePromptSubmit?(trimmed, activeResultText)
        inlinePromptText = ""
    }

    func performPrimaryAction() {
        performWrite(onPrimaryAction)
    }

    func performSecondaryAction() {
        performWrite(onSecondaryAction)
    }

    private func performWrite(_ action: ((String) -> Void)?) {
        guard canUseActionButtons, let action else { return }
        action(activeActionText)
    }

    func copyActiveResult() {
        guard canCopy else { return }
        copyTask?.cancel()
        copyTitle = clipboard.copy(activeResultText) ? tr("已复制") : tr("复制失败")
        copyTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1_500))
            guard !Task.isCancelled else { return }
            self?.resetCopyFeedback()
        }
    }

    private func resetCopyFeedback() {
        copyTask?.cancel()
        copyTask = nil
        if copyTitle != tr("复制") { copyTitle = tr("复制") }
    }

    func adoptServiceGroup(id: UUID) {
        guard phase == .completed, pendingWrite == nil else { return }
        guard let selectedGroup = serviceGroups.first(where: { $0.id == id }), selectedGroup.hasOutput else {
            return
        }

        keyboard.target = nil
        if activeServiceGroup?.id != id { snapshotID = UUID() }
        resetCopyFeedback()
        adoptionHighlightTask?.cancel()

        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
            serviceGroups = serviceGroups.map { group in
                var updated = group
                updated.isPrimary = group.id == id
                return updated
            }
            expandedServiceGroupIDs.insert(id)
            recentlyAdoptedGroupID = id
            scrollTargetGroupID = id
            text = selectedGroup.contentText
            subtitle = selectedGroup.serviceName
            providerName = selectedGroup.providerName ?? providerName
            sortGroups()
        }

        adoptionHighlightTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_150_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.24)) {
                recentlyAdoptedGroupID = nil
            }
        }
    }

    func consumeScrollTargetGroup(id: UUID) {
        guard scrollTargetGroupID == id else { return }
        scrollTargetGroupID = nil
    }

    func toggleServiceGroupExpansion(id: UUID) {
        if expandedServiceGroupIDs.contains(id) {
            expandedServiceGroupIDs.remove(id)
        } else {
            expandedServiceGroupIDs.insert(id)
        }
        sanitizeExpandedServiceGroups()
    }

    func applyCompletedGroupExpansionPreference() {
        guard phase == .completed else { return }
        if expandsServiceGroupsByDefault {
            expandedServiceGroupIDs = Set(serviceGroups.map(\.id))
        } else {
            expandedServiceGroupIDs = []
        }
    }

    func preferredActionRailTopOffset(for containerHeight: CGFloat) -> CGFloat {
        let visualSafetyInset = actionRailVisualSafetyInset
        let baseTop = Self.actionRailTopInset + visualSafetyInset
        let railHeight = actionRailHeight
        let maxTop = max(baseTop, containerHeight - Self.actionRailBottomInset - visualSafetyInset - railHeight)
        guard maxTop > baseTop else { return baseTop }
        if let actionDock {
            return min(max(actionDock.railTop(height: containerHeight), baseTop), maxTop)
        }

        let desiredTop = min(
            max(actionRailPreferredCenterYFromTop - railHeight * 0.5, baseTop),
            maxTop
        )
        let extraHeight = max(0, containerHeight - minPanelHeight)
        let progress = easedActionRailAlignmentProgress(for: extraHeight)
        return baseTop + (desiredTop - baseTop) * progress
    }

    private func easedActionRailAlignmentProgress(for extraHeight: CGFloat) -> CGFloat {
        let startThreshold = min(Self.actionRailDynamicAlignmentStartThreshold, Self.actionRailDynamicAlignmentActivationRange * 0.45)
        let activeRange = max(Self.actionRailDynamicAlignmentActivationRange - startThreshold, 1)
        let normalized = min(max((extraHeight - startThreshold) / activeRange, 0), 1)

        // easeOutCubic: 起步更稳，中段跟随更明显，尾段自然收束
        let inverse = 1 - normalized
        return 1 - inverse * inverse * inverse
    }

    func preferredHeight() -> CGFloat {
        if phase == .loading, !isLoadingExpanded {
            return Self.compactLoadingHeight
        }

        let usesCompletedChromeMetrics = self.usesCompletedChromeMetrics
        let contentVerticalInset = usesCompletedChromeMetrics ? Self.completedVerticalEdgeInset : Self.unifiedVerticalEdgeInset
        let headerHeight: CGFloat = 24 + headerTopInset + headerBottomInset
        let dividerHeight: CGFloat = 0.5
        let statusHeight: CGFloat = Self.topAccessoryRowHeight
        let bodyIsExpanded = phase == .completed || isLoadingExpanded
        let contentSpacing: CGFloat = bodyIsExpanded ? (usesCompletedChromeMetrics ? 6 : 4) : 0
        let topActionBarHeight: CGFloat = usesTopActionBarLayout
            ? Self.horizontalActionBarHeight + Self.horizontalActionBarEdgeInset * 2 + Self.horizontalActionBarVerticalInset * 2
            : 0
        let bottomActionBarHeight: CGFloat = usesBottomActionBarLayout
            ? Self.horizontalActionBarHeight + Self.horizontalActionBarEdgeInset * 2 + Self.horizontalActionBarVerticalInset * 2
            : 0
        let topActionBarDividerHeight: CGFloat = usesTopActionBarLayout ? dividerHeight : 0
        let mainContentTopInset = self.mainContentTopInset
        let mainContentBottomInset = usesBottomActionBarLayout ? 0 : contentVerticalInset
        let layoutReserve: CGFloat = usesSideRailLayout ? (usesCompletedChromeMetrics ? 4 : 2) : 4
        let usesSideRail = usesSideRailLayout
        let textMeasureWidth = max(280, preferredWidth - (usesSideRail ? actionRailSidebarWidth + 36 : 32))

        let contentHeight: CGFloat
        if serviceGroups.isEmpty {
            contentHeight = estimatedTextBlockHeight(
                previewField == .writeBack ? actionText : text,
                minimum: phase == .loading ? 54 : Self.completedStandaloneTextMinimumHeight,
                preferredTextWidth: textMeasureWidth
            )
        } else {
            let groupsHeight = serviceGroups.reduce(CGFloat.zero) { partial, group in
                partial + estimatedGroupHeight(
                    group,
                    preferredTextWidth: textMeasureWidth,
                    isExpanded: expandedServiceGroupIDs.contains(group.id)
                )
            }
            let interGroupSpacing = CGFloat(max(serviceGroups.count - 1, 0)) * 6
            contentHeight = groupsHeight + interGroupSpacing
        }

        var headerAndBodyHeight: CGFloat = 0
        headerAndBodyHeight += headerHeight
        headerAndBodyHeight += mainContentTopInset
        headerAndBodyHeight += statusHeight + extraWriteBackHeight
        headerAndBodyHeight += contentSpacing
        headerAndBodyHeight += contentHeight
        headerAndBodyHeight += mainContentBottomInset

        var actionChromeHeight: CGFloat = 0
        actionChromeHeight += topActionBarHeight
        actionChromeHeight += topActionBarDividerHeight
        actionChromeHeight += bottomActionBarHeight

        let total = headerAndBodyHeight + actionChromeHeight + layoutReserve
        let preferredTotal = usesSideRail ? max(total, minPanelHeight) : total
        return min(max(preferredTotal, minPanelHeight), maxPanelHeight)
    }

    private func sortGroups() {
        serviceGroups.sort { lhs, rhs in
            if lhs.isPrimary != rhs.isPrimary {
                return lhs.isPrimary && !rhs.isPrimary
            }
            let leftOrder = serviceOrder[lhs.id] ?? .max
            let rightOrder = serviceOrder[rhs.id] ?? .max
            if leftOrder == rightOrder {
                return lhs.serviceName.localizedStandardCompare(rhs.serviceName) == .orderedAscending
            }
            return leftOrder < rightOrder
        }
    }

    private func syncPrimaryMetadataFromActiveGroup() {
        guard let activeServiceGroup else { return }
        subtitle = activeServiceGroup.serviceName
        providerName = activeServiceGroup.providerName ?? providerName
        text = activeServiceGroup.contentText
    }

    var largeGroupHeight: CGFloat { max(120, min(400, maxPanelHeight - 150)) }

    private func estimatedGroupHeight(_ group: ResultPanelServiceGroup, preferredTextWidth: CGFloat, isExpanded: Bool) -> CGFloat {
        let baseHeader: CGFloat = 22
        guard isExpanded else {
            return baseHeader + 10
        }
        let padding: CGFloat = 10
        if group.contentText.utf8.count > NativeTextPane.largeResultThreshold {
            return baseHeader + padding + largeGroupHeight
        }
        let minimumTextHeight: CGFloat
        if usesCompletedChromeMetrics {
            minimumTextHeight = group.isStreaming
                ? Self.completedStreamingGroupMinimumTextHeight
                : Self.completedGroupMinimumTextHeight
        } else if phase == .loading {
            minimumTextHeight = 46
        } else {
            minimumTextHeight = group.isStreaming
                ? Self.completedStreamingGroupMinimumTextHeight
                : Self.completedGroupMinimumTextHeight
        }
        return baseHeader + padding + estimatedTextBlockHeight(group.contentText, minimum: minimumTextHeight, preferredTextWidth: preferredTextWidth)
    }

    private func estimatedTextBlockHeight(_ text: String, minimum: CGFloat, preferredTextWidth: CGFloat) -> CGFloat {
        guard !text.isEmpty else { return minimum }
        if text.utf8.count > NativeTextPane.largeResultThreshold { return maxPanelHeight }
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byWordWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13),
            .paragraphStyle: paragraphStyle
        ]
        let measureWidth = max(preferredTextWidth - 16, 120)
        let measuredRect = (text as NSString).boundingRect(
            with: CGSize(width: measureWidth, height: maxPanelHeight),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
        return max(minimum, ceil(measuredRect.height) + 10)
    }

    private static func estimatedHorizontalActionButtonWidth(for title: String, weight: NSFont.Weight) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 12, weight: weight)
        let width = (title as NSString).size(withAttributes: [.font: font]).width
        return ceil(width) + 18
    }

    private func sanitizeExpandedServiceGroups() {
        let currentIDs = Set(serviceGroups.map(\.id))
        expandedServiceGroupIDs = expandedServiceGroupIDs.intersection(currentIDs)
    }

    private func clearAdoptionState() {
        adoptionHighlightTask?.cancel()
        adoptionHighlightTask = nil
        recentlyAdoptedGroupID = nil
        scrollTargetGroupID = nil
    }
}
