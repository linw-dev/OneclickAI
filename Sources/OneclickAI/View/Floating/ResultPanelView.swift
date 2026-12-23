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
    var contentText: String
    var isPrimary: Bool
    var isError: Bool
    var isStreaming: Bool
    var isQueued = false

    var hasOutput: Bool {
        !isError && !isQueued && contentText.contains { !$0.isWhitespace }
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
        self.isPrimary = isPrimary
        self.isError = isError
        self.isStreaming = isStreaming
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
    var onAgentSelected: ((UUID) -> Void)? = nil
    var inlinePromptPlaceholder: String? = nil
    var onInlinePromptSubmit: ((String, String) -> Void)? = nil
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
    static let topAccessoryCornerRadius: CGFloat = 10
    static let actionRailTopVisualOffset: CGFloat = 0
    static let actionRailTopInset: CGFloat = panelVerticalEdgeInset + actionRailTopVisualOffset
    static let actionRailBottomInset: CGFloat = panelVerticalEdgeInset
    static let outerPanelCornerRadius: CGFloat = 20
    static let contentContainerCornerRadius: CGFloat = 14
    static let groupCardCornerRadius: CGFloat = 12
    static let groupContentCornerRadius: CGFloat = 11
    static let actionButtonCornerRadius: CGFloat = 11
    static let completedStandaloneTextMinimumHeight: CGFloat = 48
    static let completedSummaryMinimumHeight: CGFloat = 36
    static let completedGroupMinimumTextHeight: CGFloat = 30
    static let completedStreamingGroupMinimumTextHeight: CGFloat = 34
    static let actionRailMinButtonWidth: CGFloat = 18
    static let actionRailMaxButtonWidth: CGFloat = 30
    static let actionRailButtonLineHeight: CGFloat = 12
    static let actionRailButtonVerticalInset: CGFloat = 8
    static let actionRailButtonMinHeight: CGFloat = 34
    static let actionRailButtonSpacing: CGFloat = 4
    static let actionRailVerticalPadding: CGFloat = actionRailTopInset + actionRailBottomInset
    static let horizontalActionBarHeight: CGFloat = 26
    static let horizontalActionBarVerticalInset: CGFloat = 0
    static let horizontalActionBarEdgeInset: CGFloat = 6
    static let horizontalActionBarHorizontalPadding: CGFloat = 3
    static let horizontalActionBarSpacing: CGFloat = 5
    static let horizontalActionButtonHeight: CGFloat = 26
    static let horizontalActionButtonCornerRadius: CGFloat = 9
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
    @Published var statusText = ""
    @Published var statusSymbol = "sparkles"
    @Published var inlinePromptText = ""
    @Published var inlinePromptPlaceholder: String?
    @Published var primaryActionTitle = ""
    @Published var secondaryActionTitle: String?
    @Published var serviceGroups: [ResultPanelServiceGroup] = []
    @Published var expandedServiceGroupIDs: Set<UUID> = []
    @Published var isPinned = false
    @Published var recentlyAdoptedGroupID: UUID?
    @Published var scrollTargetGroupID: UUID?

    var onInlinePromptSubmit: ((String, String) -> Void)?
    var onAgentSelected: ((UUID) -> Void)?
    var onPrimaryAction: ((String) -> Void)?
    var onSecondaryAction: ((String) -> Void)?
    var onPinnedChange: ((Bool) -> Void)?
    var onClose: () -> Void = {}
    var onActionExecuted: (() -> Void)?  // 当用户执行操作时调用，用于取消正在进行的请求

    var preferredWidth: CGFloat = 520
    var maxPanelHeight: CGFloat = 520
    var actionRailPreferredCenterYFromTop: CGFloat = 112

    private var serviceOrder: [UUID: Int] = [:]
    private var adoptionHighlightTask: Task<Void, Never>?
    private let clipboard: PasteboardManager
    private var copyTask: Task<Void, Never>?
    @Published private(set) var copyTitle = tr("复制")

    init(clipboard: PasteboardManager = .shared) {
        self.clipboard = clipboard
    }

    var canCopy: Bool { activeResultText.contains { !$0.isWhitespace } }

    private var expandsServiceGroupsByDefault: Bool {
        UserDefaultsStore.shared.bool(for: PreferenceKeys.resultWindowExpandGroupsByDefault, default: true)
    }

    var actionsEnabled: Bool {
        activeActionText.contains { !$0.isWhitespace }
    }

    var showsInlinePromptEditor: Bool {
        phase == .completed && inlinePromptPlaceholder != nil && onInlinePromptSubmit != nil
    }

    var activeServiceGroup: ResultPanelServiceGroup? {
        // Primary groups are sorted first, including after a manual adoption.
        serviceGroups.first(where: \.hasOutput)
    }

    var activeResultText: String {
        activeServiceGroup?.contentText ?? (phase == .completed ? text : "")
    }

    var activeActionText: String {
        if serviceGroups.isEmpty, phase == .completed { return actionText }
        return activeResultText
    }

    var actionTitles: [String] {
        [primaryActionTitle, secondaryActionTitle, copyTitle]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var actionRailButtonWidth: CGFloat {
        let widths = actionTitles.map(estimatedVerticalActionButtonWidth(for:))
        return min(max(widths.max() ?? Self.actionRailMinButtonWidth, Self.actionRailMinButtonWidth), Self.actionRailMaxButtonWidth)
    }

    var actionRailSidebarWidth: CGFloat {
        actionRailButtonWidth + 2
    }

    var actionRailHeight: CGFloat {
        estimatedActionRailHeight()
    }

    var horizontalActionBarContentWidth: CGFloat {
        let items: [(String, NSFont.Weight)] = [
            (copyTitle, .regular),
            (secondaryActionTitle, .regular),
            (primaryActionTitle, .semibold),
        ]
        .compactMap { title, weight in
            guard let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
            return (trimmed, weight)
        }

        let widths = items.map { estimatedHorizontalActionButtonWidth(for: $0.0, weight: $0.1) }
        let totalWidth = widths.reduce(CGFloat.zero, +)
        let spacing = CGFloat(max(widths.count - 1, 0)) * Self.horizontalActionBarSpacing
        let horizontalPadding = Self.horizontalActionBarHorizontalPadding * 2
        return totalWidth + spacing + horizontalPadding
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

    var minPanelHeight: CGFloat {
        if phase == .loading {
            let loadingBaseMinimumHeight = usesCompletedChromeMetrics ? Self.completedMinimumHeight : loadingMinimumHeight
            let actionRailMinimumHeight = usesSideRailLayout
                ? estimatedActionRailHeight() + actionRailRequiredVerticalPadding
                : 0
            let horizontalActionBarMinimumHeight = usesHorizontalActionBarLayout
                ? Self.horizontalActionBarHeight + Self.horizontalActionBarVerticalInset * 2 + Self.horizontalActionBarEdgeInset * 2
                : 0
            return isLoadingExpanded
                ? max(loadingBaseMinimumHeight, actionRailMinimumHeight, horizontalActionBarMinimumHeight)
                : Self.compactLoadingHeight
        }

        let actionRailMinimumHeight = usesSideRailLayout
            ? estimatedActionRailHeight() + actionRailRequiredVerticalPadding
            : 0
        let horizontalActionBarMinimumHeight = usesHorizontalActionBarLayout
            ? Self.horizontalActionBarHeight + Self.horizontalActionBarVerticalInset * 2 + Self.horizontalActionBarEdgeInset * 2
            : 0
        return max(Self.completedMinimumHeight, actionRailMinimumHeight, horizontalActionBarMinimumHeight)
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
        clearAdoptionState()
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
    }

    func configureLoading(
        title: String,
        subtitle: String,
        providerName: String? = nil,
        summaryText: String,
        statusText: String,
        isPinned: Bool,
        actionLayout: ResultWindowActionLayout,
        primaryActionTitle: String? = nil,
        secondaryActionTitle: String? = nil,
        preferredWidth: CGFloat,
        maxPanelHeight: CGFloat,
        minimumHeight: CGFloat = ResultPanelState.loadingExpandedMinimumHeight,
        startCollapsed: Bool = false
    ) {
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
        let previousOrder = serviceOrder.updateValue(order, forKey: id)
        if let index = serviceGroups.firstIndex(where: { $0.id == id }) {
            let previous = serviceGroups[index]
            guard previous != next || previousOrder != order else { return }
            serviceGroups[index] = next
            if previous.isPrimary != isPrimary || previousOrder != order { sortGroups() }
        } else {
            let needsSort = isPrimary || serviceGroups.last.map { (serviceOrder[$0.id] ?? 0) > order } == true
            serviceGroups.append(next)
            expandedServiceGroupIDs.insert(id)
            if needsSort { sortGroups() }
        }
    }

    func keepPartialResult() {
        guard phase == .loading, let active = activeServiceGroup else { return }
        phase = .completed
        serviceGroups = serviceGroups.filter(\.hasOutput).map {
            var group = $0
            group.isStreaming = false
            group.isPrimary = group.id == active.id
            return group
        }
        text = active.contentText
        actionText = active.contentText
        statusText = tr("已停止，保留当前结果")
        statusSymbol = "stop.circle"
        sanitizeExpandedServiceGroups()
    }

    func apply(snapshot: ResultPanelModel) {
        phase = .completed
        isLoadingExpanded = true
        title = snapshot.title
        subtitle = snapshot.subtitle
        providerName = snapshot.providerName ?? ""
        agentOptions = snapshot.agentOptions
        selectedAgentID = snapshot.selectedAgentID
        text = snapshot.text
        actionText = snapshot.actionText ?? snapshot.text
        statusText = snapshot.statusText
        statusSymbol = snapshot.statusSymbol
        onAgentSelected = snapshot.onAgentSelected
        inlinePromptText = ""
        inlinePromptPlaceholder = snapshot.inlinePromptPlaceholder
        onInlinePromptSubmit = snapshot.onInlinePromptSubmit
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

    func setActionLayout(_ layout: ResultWindowActionLayout) {
        actionLayout = layout
    }

    func setActionLayout(
        _ layout: ResultWindowActionLayout,
        panelFrame: CGRect?,
        mouseLocation: CGPoint = NSEvent.mouseLocation
    ) {
        actionLayout = layout
        actionRailEdge = resolvedActionRailEdge(for: layout, panelFrame: panelFrame, mouseLocation: mouseLocation)
        updateHorizontalActionBarAnchor(panelFrame: panelFrame, mouseLocation: mouseLocation)
    }

    func setActionLayout(
        _ layout: ResultWindowActionLayout,
        resolvedEdge: ResultPanelActionRailEdge
    ) {
        actionLayout = layout
        actionRailEdge = layout == .followMouse ? resolvedEdge : .leading
    }

    func updateHorizontalActionBarAnchor(
        panelFrame: CGRect?,
        mouseLocation: CGPoint = NSEvent.mouseLocation
    ) {
        guard let panelFrame else { return }
        actionBarPreferredCenterXFromLeading = min(
            max(mouseLocation.x - panelFrame.minX, 0),
            panelFrame.width
        )
    }

    func preferredActionEdge(
        for layout: ResultWindowActionLayout,
        panelFrame: CGRect?,
        mouseLocation: CGPoint = NSEvent.mouseLocation
    ) -> ResultPanelActionRailEdge {
        resolvedActionRailEdge(for: layout, panelFrame: panelFrame, mouseLocation: mouseLocation)
    }

    func preferredHorizontalActionBarLeadingOffset(for containerWidth: CGFloat, contentWidth: CGFloat) -> CGFloat {
        let safeInset = Self.unifiedHorizontalEdgeInset
        let halfWidth = contentWidth * 0.5
        let clampedCenter = min(
            max(actionBarPreferredCenterXFromLeading, safeInset + halfWidth),
            max(safeInset + halfWidth, containerWidth - safeInset - halfWidth)
        )
        return clampedCenter - halfWidth
    }

    func submitInlinePrompt() {
        let trimmed = inlinePromptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onInlinePromptSubmit?(trimmed, activeResultText)
        inlinePromptText = ""
    }

    func performPrimaryAction() {
        guard actionsEnabled else { return }
        if phase == .loading {
            onActionExecuted?()
        }
        onPrimaryAction?(activeActionText)
    }

    func performSecondaryAction() {
        guard actionsEnabled else { return }
        if phase == .loading {
            onActionExecuted?()
        }
        onSecondaryAction?(activeActionText)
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
        guard phase == .completed else { return }
        guard let selectedGroup = serviceGroups.first(where: { $0.id == id }),
              !selectedGroup.isError,
              !selectedGroup.contentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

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

    private func resolvedActionRailEdge(
        for layout: ResultWindowActionLayout,
        panelFrame: CGRect?,
        mouseLocation: CGPoint
    ) -> ResultPanelActionRailEdge {
        switch layout {
        case .bottomBar, .leadingRail:
            return .leading
        case .followMouse:
            guard let panelFrame else { return .leading }
            let distances: [(ResultPanelActionRailEdge, CGFloat)] = [
                (.leading, abs(mouseLocation.x - panelFrame.minX)),
                (.trailing, abs(panelFrame.maxX - mouseLocation.x)),
                (.top, abs(panelFrame.maxY - mouseLocation.y)),
                (.bottom, abs(mouseLocation.y - panelFrame.minY)),
            ]
            return distances.min(by: { $0.1 < $1.1 })?.0 ?? .leading
        }
    }

    func preferredActionRailTopOffset(for containerHeight: CGFloat) -> CGFloat {
        let visualSafetyInset = actionRailVisualSafetyInset
        let baseTop = Self.actionRailTopInset + visualSafetyInset
        let railHeight = actionRailHeight
        let maxTop = max(baseTop, containerHeight - Self.actionRailBottomInset - visualSafetyInset - railHeight)
        guard maxTop > baseTop else { return baseTop }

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
                text,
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
        headerAndBodyHeight += statusHeight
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

    private func estimatedGroupHeight(_ group: ResultPanelServiceGroup, preferredTextWidth: CGFloat, isExpanded: Bool) -> CGFloat {
        let baseHeader: CGFloat = 22
        guard isExpanded else {
            return baseHeader + 10
        }
        let padding: CGFloat = 10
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

    private func estimatedActionRailHeight() -> CGFloat {
        let titles = [primaryActionTitle, secondaryActionTitle, tr("复制")].compactMap { $0 }
        let totalHeight = titles.reduce(CGFloat.zero) { partial, title in
            partial + estimatedActionButtonHeight(for: title)
        }
        let spacing = CGFloat(max(titles.count - 1, 0)) * Self.actionRailButtonSpacing
        return totalHeight + spacing
    }

    private func estimatedActionButtonHeight(for title: String) -> CGFloat {
        let count = max(verticalCharacters(for: title).count, 2)
        return max(
            CGFloat(count) * Self.actionRailButtonLineHeight + Self.actionRailButtonVerticalInset,
            Self.actionRailButtonMinHeight
        )
    }

    private func estimatedVerticalActionButtonWidth(for title: String) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let widestCharacter = verticalCharacters(for: title).reduce(CGFloat.zero) { partial, character in
            let width = (character as NSString).size(withAttributes: [.font: font]).width
            return max(partial, ceil(width))
        }
        return widestCharacter + 10
    }

    private func estimatedHorizontalActionButtonWidth(for title: String, weight: NSFont.Weight) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 12, weight: weight)
        let width = (title as NSString).size(withAttributes: [.font: font]).width
        return ceil(width) + 18
    }

    func verticalCharacters(for title: String) -> [String] {
        title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .map { String($0) }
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

struct ResultPanelView: View {
    @ObservedObject var model: ResultPanelState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var resultWindowActionLayout = ResultWindowActionLayout.bottomBar.rawValue
    @AppStorage(PreferenceKeys.resultWindowExpandGroupsByDefault) private var resultWindowExpandGroupsByDefault = true
    @FocusState private var isInlinePromptFocused: Bool
    @ViewState private var hoveredActionRailButtonID: String?
    @ViewState private var hoveredHorizontalActionButtonID: String?
    @ViewState private var hoveredHeaderAgentID: UUID?
    @Namespace private var actionRailSelectionNamespace
    @Namespace private var adoptedBadgeNamespace
    @Namespace private var headerAgentSelectionNamespace

    private var outerPanelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ResultPanelState.outerPanelCornerRadius, style: .continuous)
    }

    private var topAccessoryShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ResultPanelState.topAccessoryCornerRadius, style: .continuous)
    }

    var body: some View {
        mainView
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(panelBackground)
            .overlay(alignment: .top, content: topHighlight)
            .overlay(content: panelBorder)
            .clipShape(outerPanelShape)
            .shadow(color: .black.opacity(reduceMotion ? 0.08 : 0.12), radius: 14, y: 6)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.88), value: model.serviceGroups.map(\.id))
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.9), value: model.isLoadingExpanded)
            .onAppear(perform: handleAppear)
            .onHover { FloatingPanel.shared.setResultHovering($0) }
            .onChange(of: isInlinePromptFocused) { FloatingPanel.shared.setPromptFocused($0) }
            .onChange(of: resultWindowActionLayout, perform: handleActionLayoutChange)
            .onChange(of: resultWindowExpandGroupsByDefault, perform: handleExpandGroupsChange)
    }

    private func handleAppear() {
        FloatingPanel.shared.applyResultActionLayoutPreference(animated: false)
        if model.phase == .completed {
            model.applyCompletedGroupExpansionPreference()
        }
    }

    private func handleActionLayoutChange(_: String) {
        FloatingPanel.shared.applyResultActionLayoutPreference(animated: true)
    }

    private func handleExpandGroupsChange(_: Bool) {
        guard model.phase == .completed else { return }
        model.applyCompletedGroupExpansionPreference()
        FloatingPanel.shared.refreshResultLayout(animated: true)
    }

    private var panelBackground: some View {
        outerPanelShape.fill(.regularMaterial)
    }

    private func topHighlight() -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.03))
            .frame(height: 1)
            .clipShape(RoundedRectangle(cornerRadius: ResultPanelState.outerPanelCornerRadius, style: .continuous))
    }

    private func panelBorder() -> some View {
        outerPanelShape.strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8)
    }

    @ViewBuilder
    private var mainView: some View {
        if usesSideActionColumn {
            HStack(spacing: 0) {
                if usesLeadingActionColumn {
                    actionSidebar
                    thinVerticalDivider
                }

                mainContentColumn

                if usesTrailingActionColumn {
                    thinVerticalDivider
                    actionSidebar
                }
            }
        } else {
            mainContentColumn
        }
    }

    private var showsExpandedChrome: Bool {
        model.phase == .completed || model.isLoadingExpanded
    }

    private var showsExpandedBody: Bool {
        model.phase == .completed || model.isLoadingExpanded
    }

    private var showsBottomFooter: Bool {
        false
    }

    private var usesSideActionColumn: Bool {
        showsExpandedBody && model.usesSideRailLayout
    }

    private var usesLeadingActionColumn: Bool {
        usesSideActionColumn && model.actionRailEdge == .leading
    }

    private var usesTrailingActionColumn: Bool {
        usesSideActionColumn && model.actionRailEdge == .trailing
    }

    private var usesTopActionBar: Bool {
        showsExpandedBody && model.usesTopActionBarLayout
    }

    private var usesBottomActionBar: Bool {
        showsExpandedBody && model.usesBottomActionBarLayout
    }

    private var currentActionLayout: ResultWindowActionLayout {
        ResultWindowActionLayout(rawValue: resultWindowActionLayout) ?? .bottomBar
    }

    private func actionChromeTransition(for edge: ResultPanelActionRailEdge) -> AnyTransition {
        switch edge {
        case .leading:
            return .move(edge: .leading).combined(with: .opacity)
        case .trailing:
            return .move(edge: .trailing).combined(with: .opacity)
        case .top:
            return .move(edge: .top).combined(with: .opacity)
        case .bottom:
            return .move(edge: .bottom).combined(with: .opacity)
        }
    }

    private func horizontalActionBarAlignment(for edge: ResultPanelActionRailEdge) -> Alignment {
        switch edge {
        case .top:
            return .topLeading
        case .bottom:
            return .bottomLeading
        case .leading, .trailing:
            return .center
        }
    }

    private var mainContentColumn: some View {
        VStack(spacing: 0) {
            if usesTopActionBar {
                horizontalActionBarContainer(edge: .top)
            }

            if showsExpandedChrome {
                header
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            mainContentSection

            if usesBottomActionBar {
                horizontalActionBarContainer(edge: .bottom)
            }
        }
    }

    private var contentVerticalInset: CGFloat {
        model.usesCompletedChromeMetrics ? ResultPanelState.completedVerticalEdgeInset : ResultPanelState.unifiedVerticalEdgeInset
    }

    private var statusBadge: some View {
        HStack(spacing: 6) {
            if model.phase == .loading {
                ProgressView()
                    .controlSize(.small)
                    .tint(.accentColor)
            } else {
                Image(systemName: model.statusSymbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Text(model.statusText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: ResultPanelState.topAccessoryRowHeight, alignment: .center)
        .background(
            topAccessoryShape
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            topAccessoryShape
                .strokeBorder(Color.white.opacity(0.05), lineWidth: 0.6)
        )
    }

    private var inlinePromptEditor: some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isInlinePromptFocused ? Color.accentColor.opacity(0.88) : Color.secondary)

                TextField(
                    "",
                    text: $model.inlinePromptText,
                    prompt: Text(model.inlinePromptPlaceholder ?? "")
                        .foregroundColor(.secondary.opacity(0.82))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .focused($isInlinePromptFocused)
                .accessibilityLabel(tr("修改或更正生成结果"))
                .onSubmit {
                    model.submitInlinePrompt()
                }

                Button {
                    model.submitInlinePrompt()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(
                            model.inlinePromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Color.secondary.opacity(0.9)
                                : Color.accentColor
                        )
                }
                .buttonStyle(.plain)
                .disabled(model.inlinePromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help(tr("根据你的补充说明重新生成结果"))
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .center)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(isInlinePromptFocused ? 0.14 : 0.10))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isInlinePromptFocused
                            ? Color.accentColor.opacity(0.42)
                            : Color.white.opacity(0.08),
                        lineWidth: isInlinePromptFocused ? 0.95 : 0.7
                    )
            )
            .overlay {
                Capsule(style: .continuous)
                    .stroke(Color.black.opacity(isInlinePromptFocused ? 0.10 : 0.06), lineWidth: 1.1)
                    .blur(radius: 1.1)
                    .offset(y: 0.6)
                    .mask(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.clear, .black.opacity(0.95)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
            }
            .overlay {
                Capsule(style: .continuous)
                    .stroke(Color.white.opacity(isInlinePromptFocused ? 0.11 : 0.07), lineWidth: 0.9)
                    .blur(radius: 0.8)
                    .offset(y: -0.5)
                    .mask(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.white.opacity(0.95), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
            }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: ResultPanelState.topAccessoryRowHeight, alignment: .center)
        .background(
            topAccessoryShape
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            topAccessoryShape
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
        )
    }

    private var thinHorizontalDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.045))
            .frame(height: 0.5)
    }

    private var thinVerticalDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.045))
            .frame(width: 0.5)
    }

    @ViewBuilder
    private var contentArea: some View {
        contentView
    }

    @ViewBuilder
    private var contentView: some View {
        if model.serviceGroups.isEmpty {
            textBlock(model.text, emptyFallback: model.phase == .loading ? tr("正在等待首个服务响应…") : tr("暂无结果"))
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    groupedServiceContent
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(ResultPanelState.groupedContentContainerInset)
                .background(
                    RoundedRectangle(cornerRadius: ResultPanelState.contentContainerCornerRadius, style: .continuous)
                        .fill(Color.black.opacity(0.10))
                )
                .onAppear {
                    scrollToRequestedGroupIfNeeded(using: proxy, animated: false)
                }
                .onChange(of: model.scrollTargetGroupID) { _ in
                    scrollToRequestedGroupIfNeeded(using: proxy, animated: true)
                }
            }
        }
    }

    private func scrollToRequestedGroupIfNeeded(
        using proxy: ScrollViewProxy,
        animated: Bool
    ) {
        guard let targetID = model.scrollTargetGroupID else { return }

        DispatchQueue.main.async {
            let performScroll = {
                proxy.scrollTo(targetID, anchor: .top)
            }
            if animated, !reduceMotion {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    performScroll()
                }
            } else {
                performScroll()
            }
            model.consumeScrollTargetGroup(id: targetID)
        }
    }

    private var groupedServiceContent: some View {
        LazyVStack(alignment: .leading, spacing: 6) {
            ForEach(model.serviceGroups) { group in
                serviceGroupSection(group)
                    .id(group.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func textBlock(_ text: String, emptyFallback: String) -> some View {
        ScrollView {
            Text(text.isEmpty ? emptyFallback : text)
                .font(.system(size: 13))
                .foregroundStyle(text.isEmpty ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(10)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: ResultPanelState.contentContainerCornerRadius, style: .continuous)
                .fill(Color.black.opacity(0.12))
        )
    }

    private func serviceGroupSection(
        _ group: ResultPanelServiceGroup,
        fillsAvailableHeight: Bool = false
    ) -> some View {
        let isExpanded = model.expandedServiceGroupIDs.contains(group.id)
        let canAdopt = model.phase == .completed && group.hasOutput
        let isFreshlyAdopted = model.recentlyAdoptedGroupID == group.id

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Button {
                    model.toggleServiceGroupExpansion(id: group.id)
                    FloatingPanel.shared.refreshResultLayout(animated: true)
                } label: {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12, height: 12)
                }
                .buttonStyle(.plain)

                adoptionBadge(for: group, canAdopt: canAdopt, isFreshlyAdopted: isFreshlyAdopted)

                Button {
                    model.toggleServiceGroupExpansion(id: group.id)
                    FloatingPanel.shared.refreshResultLayout(animated: true)
                } label: {
                    HStack(spacing: 6) {
                        Text(group.serviceName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if let providerName = group.providerName,
                           !providerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            resultBadge(providerName, tint: .secondary)
                        }

                        if group.isStreaming && !group.isQueued {
                            streamingBadge
                        }

                        if group.isError {
                            resultBadge(tr("失败"), tint: .orange)
                        }

                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if isExpanded {
                Text(group.displayText)
                    .font(.system(size: 13))
                    .foregroundStyle(group.isError ? Color.secondary : Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: ResultPanelState.groupContentCornerRadius, style: .continuous)
                            .fill(Color.white.opacity(group.isError ? 0.05 : 0.07))
                    )
            }
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: fillsAvailableHeight ? .infinity : nil,
            alignment: .topLeading
        )
        .padding(.horizontal, ResultPanelState.groupCardHorizontalInset)
        .padding(.vertical, ResultPanelState.groupCardVerticalInset)
        .background(
            RoundedRectangle(cornerRadius: ResultPanelState.groupCardCornerRadius, style: .continuous)
                .fill(
                    group.isPrimary
                        ? Color.accentColor.opacity(isFreshlyAdopted ? 0.14 : 0.08)
                        : Color.white.opacity(0.04)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: ResultPanelState.groupCardCornerRadius, style: .continuous)
                .strokeBorder(
                    group.isPrimary
                        ? Color.accentColor.opacity(isFreshlyAdopted ? 0.42 : 0.18)
                        : Color.white.opacity(0.06),
                    lineWidth: group.isPrimary ? 0.95 : 0.8
                )
        )
        .shadow(
            color: group.isPrimary
                ? Color.accentColor.opacity(isFreshlyAdopted ? 0.16 : 0.08)
                : .clear,
            radius: isFreshlyAdopted ? 12 : 6,
            y: 0
        )
        .scaleEffect(isFreshlyAdopted && !reduceMotion ? 1.01 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: group.isPrimary)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: isFreshlyAdopted)
    }

    @ViewBuilder
    private func adoptionBadge(
        for group: ResultPanelServiceGroup,
        canAdopt: Bool,
        isFreshlyAdopted: Bool
    ) -> some View {
        if group.isPrimary {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(tr("已采用"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background {
                Capsule(style: .continuous)
                    .fill(Color.accentColor.opacity(isFreshlyAdopted ? 0.20 : 0.14))
                    .matchedGeometryEffect(id: "activeServiceGroupBadgeBackground", in: adoptedBadgeNamespace)
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(isFreshlyAdopted ? 0.42 : 0.26), lineWidth: 0.85)
            }
            .shadow(color: Color.accentColor.opacity(isFreshlyAdopted ? 0.22 : 0.10), radius: isFreshlyAdopted ? 10 : 5, y: 0)
            .scaleEffect(isFreshlyAdopted && !reduceMotion ? 1.05 : 1)
        } else if canAdopt {
            Button {
                model.adoptServiceGroup(id: group.id)
            } label: {
                Text(tr("采用此结果"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private var actionRail: some View {
        VStack(spacing: ResultPanelState.actionRailButtonSpacing) {
            actionRailButton(
                id: "primary",
                title: model.primaryActionTitle,
                prominentByDefault: true,
                action: model.performPrimaryAction
            )

            if let secondaryActionTitle = model.secondaryActionTitle,
               model.onSecondaryAction != nil {
                actionRailButton(
                    id: "secondary",
                    title: secondaryActionTitle,
                    prominentByDefault: false,
                    action: model.performSecondaryAction
                )
            }

            actionRailButton(
                id: "copy",
                title: model.copyTitle,
                prominentByDefault: false,
                action: model.copyActiveResult
            )
        }
        .frame(width: model.actionRailButtonWidth, alignment: .top)
    }

    private func actionRailButton(
        id: String,
        title: String,
        prominentByDefault: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let characters = model.verticalCharacters(for: title)
        let isAccented = hoveredActionRailButtonID == id || (hoveredActionRailButtonID == nil && prominentByDefault)

        return ActionRailButtonView(
            characters: characters,
            width: model.actionRailButtonWidth,
            accented: isAccented,
            enabled: id == "copy" ? model.canCopy : model.actionsEnabled,
            action: action,
            selectionNamespace: actionRailSelectionNamespace,
            onHoverChanged: { hovered in
                if hovered {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                        hoveredActionRailButtonID = id
                    }
                } else if hoveredActionRailButtonID == id {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                        hoveredActionRailButtonID = nil
                    }
                }
            }
        )
    }

    private var actionSidebar: some View {
        GeometryReader { proxy in
            let topOffset = model.preferredActionRailTopOffset(for: proxy.size.height)

            VStack(spacing: 0) {
                Color.clear
                    .frame(height: topOffset)

                actionRail

                Spacer(minLength: ResultPanelState.actionRailBottomInset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 0.5)
        .frame(width: model.actionRailSidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(
            LinearGradient(
                colors: [Color.white.opacity(0.03), Color.white.opacity(0.008)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .transition(actionChromeTransition(for: model.actionRailEdge))
    }

    private var mainContentSection: some View {
        VStack(alignment: .leading, spacing: model.usesCompletedChromeMetrics ? 6 : (showsExpandedBody ? 4 : 0)) {
            Group {
                if model.showsInlinePromptEditor {
                    inlinePromptEditor
                } else {
                    statusBadge
                }
            }
            .frame(maxWidth: .infinity, alignment: showsExpandedBody ? .leading : .center)

            if showsExpandedBody {
                contentArea
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.top, model.mainContentTopInset)
        .padding(.bottom, usesBottomActionBar ? 0 : contentVerticalInset)
        .padding(.trailing, usesTrailingActionColumn ? ResultPanelState.leadingRailContentLeadingInset : ResultPanelState.unifiedHorizontalEdgeInset)
        .padding(.leading, usesLeadingActionColumn ? ResultPanelState.leadingRailContentLeadingInset : ResultPanelState.unifiedHorizontalEdgeInset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var horizontalActionButtons: some View {
        HStack(spacing: ResultPanelState.horizontalActionBarSpacing) {
            horizontalActionButton(
                id: "copy",
                title: model.copyTitle,
                prominentByDefault: false,
                action: model.copyActiveResult
            )

            if let secondaryActionTitle = model.secondaryActionTitle,
               model.onSecondaryAction != nil {
                horizontalActionButton(
                    id: "secondary",
                    title: secondaryActionTitle,
                    prominentByDefault: false,
                    action: model.performSecondaryAction
                )
            }

            horizontalActionButton(
                id: "primary",
                title: model.primaryActionTitle,
                prominentByDefault: true,
                action: model.performPrimaryAction
            )
        }
        .frame(height: ResultPanelState.horizontalActionButtonHeight)
    }

    private func horizontalActionButton(
        id: String,
        title: String,
        prominentByDefault: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let isAccented = hoveredHorizontalActionButtonID == id || (hoveredHorizontalActionButtonID == nil && prominentByDefault)

        return HorizontalActionButtonView(
            title: title,
            accented: isAccented,
            enabled: id == "copy" ? model.canCopy : model.actionsEnabled,
            action: action,
            selectionNamespace: actionRailSelectionNamespace,
            onHoverChanged: { hovered in
                if hovered {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                        hoveredHorizontalActionButtonID = id
                    }
                } else if hoveredHorizontalActionButtonID == id {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                        hoveredHorizontalActionButtonID = nil
                    }
                }
            }
        )
    }

    private func horizontalActionBar(edge: ResultPanelActionRailEdge) -> some View {
        GeometryReader { proxy in
            let contentWidth = min(
                model.horizontalActionBarContentWidth,
                max(proxy.size.width - ResultPanelState.unifiedHorizontalEdgeInset * 2, 0)
            )
            let leadingOffset = model.preferredHorizontalActionBarLeadingOffset(
                for: proxy.size.width,
                contentWidth: contentWidth
            )

            ZStack(alignment: horizontalActionBarAlignment(for: edge)) {
                horizontalActionButtons
                    .frame(width: contentWidth, alignment: .leading)
                    .padding(.horizontal, ResultPanelState.horizontalActionBarHorizontalPadding)
                    .padding(.vertical, ResultPanelState.horizontalActionBarVerticalInset)
                    .offset(x: leadingOffset)
                    .transition(actionChromeTransition(for: edge))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: horizontalActionBarAlignment(for: edge))
        }
        .frame(height: ResultPanelState.horizontalActionBarHeight)
    }

    private func horizontalActionBarContainer(edge: ResultPanelActionRailEdge) -> some View {
        VStack(spacing: 0) {
            if edge == .top {
                horizontalActionBar(edge: edge)
                    .padding(.vertical, ResultPanelState.horizontalActionBarEdgeInset)

                thinHorizontalDivider
                    .transition(.opacity)
            } else {
                horizontalActionBar(edge: edge)
                    .padding(.vertical, ResultPanelState.horizontalActionBarEdgeInset)
            }
        }
        .transition(actionChromeTransition(for: edge))
    }

    private var streamingBadge: some View {
        HStack(spacing: 4) {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.8)
            Text(tr("响应中"))
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
    }

    private func resultBadge(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.12))
            )
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            headerAgentSwitcher
            .frame(maxWidth: .infinity, alignment: .leading)

            if model.phase == .loading, model.actionsEnabled {
                Button {
                    model.onActionExecuted?()
                } label: {
                    Label(tr("停止"), systemImage: "stop.fill").font(.caption)
                }
                .help(tr("停止生成，保留当前结果"))
            }

            Button {
                model.isPinned.toggle()
                model.onPinnedChange?(model.isPinned)
            } label: {
                Image(systemName: model.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(model.isPinned ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .help(model.isPinned ? tr("取消置顶") : tr("置顶窗口"))

            Button(action: model.onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .help(model.phase == .loading ? tr("取消并关闭 (Esc)") : tr("关闭 (Esc)"))
        }
        .padding(.horizontal, 8)
        .padding(.top, model.headerTopInset)
        .padding(.bottom, model.headerBottomInset)
    }

    @ViewBuilder
    private var headerAgentSwitcher: some View {
        if model.phase == .completed,
           model.agentOptions.count > 1,
           let selectedAgentID = model.selectedAgentID,
           model.onAgentSelected != nil {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.agentOptions) { option in
                        let isSelected = option.id == selectedAgentID
                        let isHovered = hoveredHeaderAgentID == option.id

                        Button {
                            guard !isSelected else { return }
                            model.onAgentSelected?(option.id)
                        } label: {
                            headerAgentChip(
                                title: option.name,
                                isSelected: isSelected,
                                isHovered: isHovered,
                                isInteractive: true
                            )
                        }
                        .buttonStyle(.plain)
                        .onHover { hovered in
                            guard option.id != selectedAgentID else { return }
                            if hovered {
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                                    hoveredHeaderAgentID = option.id
                                }
                            } else if hoveredHeaderAgentID == option.id {
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                                    hoveredHeaderAgentID = nil
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            headerAgentChip(
                title: headerAgentDisplayName,
                isSelected: false,
                isHovered: false,
                isInteractive: false
            )
        }
    }

    private var headerAgentDisplayName: String {
        if let selectedAgentID = model.selectedAgentID,
           let option = model.agentOptions.first(where: { $0.id == selectedAgentID }) {
            return option.name
        }
        return model.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("结果") : model.title
    }

    private func headerAgentChip(
        title: String,
        isSelected: Bool,
        isHovered: Bool,
        isInteractive: Bool
    ) -> some View {
        Text(title)
            .font(.system(size: 12.5, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(
                isSelected
                    ? Color.accentColor
                    : (isInteractive && isHovered ? Color.accentColor.opacity(0.92) : Color.primary)
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(backgroundFillColor(isSelected: isSelected, isHovered: isHovered, isInteractive: isInteractive))
                    .overlay {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(Color.accentColor.opacity(0.12))
                                .matchedGeometryEffect(
                                    id: "headerAgentSelectionBackground",
                                    in: headerAgentSelectionNamespace,
                                    properties: .frame,
                                    anchor: .center,
                                    isSource: true
                                )
                        }
                    }
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        borderColor(isSelected: isSelected, isHovered: isHovered, isInteractive: isInteractive),
                        lineWidth: isSelected ? 0.85 : 0.7
                    )
            )
            .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.84), value: isSelected)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: isHovered)
    }

    private func backgroundFillColor(isSelected: Bool, isHovered: Bool, isInteractive: Bool) -> Color {
        if isSelected {
            return Color.accentColor.opacity(0.16)
        }
        if isInteractive && isHovered {
            return Color.accentColor.opacity(0.08)
        }
        return Color.white.opacity(isInteractive ? 0.048 : 0.055)
    }

    private func borderColor(isSelected: Bool, isHovered: Bool, isInteractive: Bool) -> Color {
        if isSelected {
            return Color.accentColor.opacity(0.28)
        }
        if isInteractive && isHovered {
            return Color.accentColor.opacity(0.18)
        }
        return Color.white.opacity(0.06)
    }
}

private struct ActionRailButtonView: View {
    let characters: [String]
    let width: CGFloat
    let accented: Bool
    let enabled: Bool
    let action: () -> Void
    let selectionNamespace: Namespace.ID
    let onHoverChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var isHovered = false

    private var buttonHeight: CGFloat {
        max(
            CGFloat(max(characters.count, 2)) * ResultPanelState.actionRailButtonLineHeight + ResultPanelState.actionRailButtonVerticalInset,
            ResultPanelState.actionRailButtonMinHeight
        )
    }

    var body: some View {
        let buttonShape = RoundedRectangle(cornerRadius: ResultPanelState.actionButtonCornerRadius, style: .continuous)

        Button(action: action) {
            VStack(spacing: 1) {
                ForEach(Array(characters.enumerated()), id: \.offset) { _, character in
                    Text(character)
                        .font(.system(size: 11.5, weight: accented ? .semibold : .medium))
                        .foregroundStyle(textColor)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: width)
            .frame(minHeight: buttonHeight)
            .padding(.vertical, 2)
            .contentShape(buttonShape)
            .background {
                buttonBackgroundLayer
                    .allowsHitTesting(false)
            }
            .overlay {
                buttonBorderLayer
                    .allowsHitTesting(false)
            }
            .shadow(color: accented ? Color.accentColor.opacity(isHovered ? 0.14 : 0.08) : .clear, radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .scaleEffect(isHovered && enabled && !reduceMotion ? 1.015 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: isHovered)
        .onHover { hovered in
            isHovered = hovered
            onHoverChanged(hovered)
        }
        .contentShape(buttonShape)
    }

    @ViewBuilder
    private var buttonBackgroundLayer: some View {
        let shape = RoundedRectangle(cornerRadius: ResultPanelState.actionButtonCornerRadius, style: .continuous)

        shape
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.07),
                        Color.white.opacity(0.035),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay {
                if accented {
                    shape
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.accentColor.opacity(enabled ? (isHovered ? 0.34 : 0.24) : 0.12),
                                    Color.accentColor.opacity(enabled ? (isHovered ? 0.22 : 0.14) : 0.08),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .matchedGeometryEffect(
                            id: "actionRailSelectionBackground",
                            in: selectionNamespace,
                            properties: .frame,
                            anchor: .center,
                            isSource: accented
                        )
                }
            }
    }

    @ViewBuilder
    private var buttonBorderLayer: some View {
        let shape = RoundedRectangle(cornerRadius: ResultPanelState.actionButtonCornerRadius, style: .continuous)

        shape
            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
            .overlay {
                if accented {
                    shape
                        .strokeBorder(Color.white.opacity(isHovered ? 0.26 : 0.18), lineWidth: 0.7)
                        .matchedGeometryEffect(
                            id: "actionRailSelectionBorder",
                            in: selectionNamespace,
                            properties: .frame,
                            anchor: .center,
                            isSource: accented
                        )
                }
            }
    }

    private var buttonBorderColor: Color {
        if accented {
            return Color.white.opacity(isHovered ? 0.26 : 0.18)
        }
        return Color.white.opacity(isHovered ? 0.16 : 0.08)
    }

    private var textColor: Color {
        if accented {
            return enabled ? Color.white.opacity(0.96) : Color.white.opacity(0.58)
        }
        return enabled ? Color.primary.opacity(isHovered ? 0.96 : 0.88) : Color.secondary.opacity(0.72)
    }
}

private struct HorizontalActionButtonView: View {
    let title: String
    let accented: Bool
    let enabled: Bool
    let action: () -> Void
    let selectionNamespace: Namespace.ID
    let onHoverChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var isHovered = false

    private var buttonShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ResultPanelState.horizontalActionButtonCornerRadius, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: accented ? .semibold : .medium))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .frame(height: ResultPanelState.horizontalActionButtonHeight)
                .contentShape(buttonShape)
                .background {
                    backgroundLayer
                        .allowsHitTesting(false)
                }
                .overlay {
                    borderLayer
                        .allowsHitTesting(false)
                }
                .shadow(color: accented ? Color.accentColor.opacity(isHovered ? 0.12 : 0.08) : .clear, radius: 5, y: 1.5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .scaleEffect(isHovered && enabled && !reduceMotion ? 1.01 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: isHovered)
        .onHover { hovered in
            isHovered = hovered
            onHoverChanged(hovered)
        }
        .contentShape(buttonShape)
    }

    @ViewBuilder
    private var backgroundLayer: some View {
        buttonShape
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.07),
                        Color.white.opacity(0.035),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay {
                if accented {
                    buttonShape
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.accentColor.opacity(enabled ? (isHovered ? 0.34 : 0.24) : 0.12),
                                    Color.accentColor.opacity(enabled ? (isHovered ? 0.22 : 0.14) : 0.08),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .matchedGeometryEffect(
                            id: "horizontalActionBarSelectionBackground",
                            in: selectionNamespace,
                            properties: .frame,
                            anchor: .center,
                            isSource: accented
                        )
                }
            }
    }

    @ViewBuilder
    private var borderLayer: some View {
        buttonShape
            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
            .overlay {
                if accented {
                    buttonShape
                        .strokeBorder(Color.white.opacity(isHovered ? 0.24 : 0.16), lineWidth: 0.7)
                        .matchedGeometryEffect(
                            id: "horizontalActionBarSelectionBorder",
                            in: selectionNamespace,
                            properties: .frame,
                            anchor: .center,
                            isSource: accented
                        )
                }
            }
    }

    private var textColor: Color {
        if accented {
            return enabled ? Color.white.opacity(0.96) : Color.white.opacity(0.58)
        }
        return enabled ? Color.primary.opacity(isHovered ? 0.96 : 0.88) : Color.secondary.opacity(0.72)
    }
}
