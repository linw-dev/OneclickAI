import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class FloatingPanel: ObservableObject {
    static let shared = FloatingPanel()
    private static let loadingPresentationHeight: CGFloat = ResultPanelState.loadingExpandedMinimumHeight
    private static let compactLoadingHeight: CGFloat = ResultPanelState.compactLoadingHeight

    private let progressModel = FloatingProgressModel()
    private let resultState = ResultPanelState()
    private var progressPanel: OneclickFloatingPanel?
    private var resultPanel: OneclickResultWindow?
    private var progressDismissTask: Task<Void, Never>?
    private var resultDismissTask: Task<Void, Never>?
    private var layoutTask: Task<Void, Never>?
    private var isHoveringResult = false
    private var isPromptFocused = false
    private var preserveTopAnchorDuringLoadingExpansion = false
    var onResultWindowCloseRequested: (() -> Void)?
    var onActionExecutedDuringLoading: (() -> Void)?  // 当用户在 loading 阶段执行操作时调用

    private init() {
        // 设置 resultState 的回调
        resultState.onActionExecuted = { [weak self] in
            self?.onActionExecutedDuringLoading?()
        }
    }

    func showProgress(text: String) {
        if resultPanel != nil, resultState.phase == .loading {
            updateLiveResult(statusText: text)
            return
        }

        progressDismissTask?.cancel()
        progressDismissTask = nil
        progressModel.showProgress(text: text)
        let panel = ensureProgressPanel(anchorPoint: NSEvent.mouseLocation)
        let frame = makeProgressFrame(size: progressModel.preferredSize, anchorPoint: NSEvent.mouseLocation)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hideProgress() {
        progressDismissTask?.cancel()
        progressDismissTask = nil
        progressPanel?.orderOut(nil)
        progressPanel = nil
    }

    func showHint(text: String) {
        progressDismissTask?.cancel()
        progressModel.showHint(text: text)
        let panel = ensureProgressPanel(anchorPoint: NSEvent.mouseLocation)
        let frame = makeProgressFrame(size: progressModel.preferredSize, anchorPoint: NSEvent.mouseLocation)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
        progressDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            self.hideProgress()
        }
    }

    func enqueueRequest(_ run: @escaping @MainActor () async -> Void) {
        resultState.enqueueRequest(run)
    }

    func beginLiveResult(
        title: String,
        subtitle: String,
        providerName: String? = nil,
        summaryText: String,
        statusText: String,
        primaryActionTitle: String? = nil,
        secondaryActionTitle: String? = nil,
        onPrimaryAction: ((String) -> Void)? = nil,
        onSecondaryAction: ((String) -> Void)? = nil,
        anchorRect: CGRect? = nil,
        preserveCurrentWindowPosition: Bool = false
    ) {
        resultDismissTask?.cancel()
        resultDismissTask = nil
        layoutTask?.cancel()
        layoutTask = nil
        hideProgress()

        let presentation = makeResultPresentation(anchorRect: anchorRect, preferredHeight: Self.loadingPresentationHeight)
        let pinnedByDefault = UserDefaultsStore.shared.bool(for: PreferenceKeys.pinResultWindowWhenDisplayed, default: false)
        let shouldPreserveCurrentWindowPosition = preserveCurrentWindowPosition && resultPanel?.isVisible == true
        preserveTopAnchorDuringLoadingExpansion = shouldPreserveCurrentWindowPosition
        let initialFrame: CGRect
        if shouldPreserveCurrentWindowPosition, let existingFrame = resultPanel?.frame {
            initialFrame = clampedResultFrame(
                CGRect(
                    x: existingFrame.minX,
                    y: existingFrame.maxY - Self.compactLoadingHeight,
                    width: existingFrame.width,
                    height: Self.compactLoadingHeight
                ),
                referenceFrame: existingFrame
            )
        } else {
            initialFrame = compactResultFrame(from: presentation.frame, compactHeight: Self.compactLoadingHeight)
        }

        if resultPanel == nil {
            let window = makeResultWindow(frame: initialFrame, isPinned: pinnedByDefault)
            window.minSize = CGSize(width: 460, height: Self.compactLoadingHeight)
            window.contentView = makeResultContentView()
            resultPanel = window
        } else {
            resultPanel?.minSize = CGSize(width: 460, height: Self.compactLoadingHeight)
            resultPanel?.setFrame(initialFrame, display: true)
            resultPanel?.isPinned = pinnedByDefault
        }

        resultState.configureLoading(
            title: title,
            subtitle: subtitle,
            providerName: providerName,
            summaryText: summaryText,
            statusText: statusText,
            isPinned: pinnedByDefault,
            actionLayout: preferredActionLayout(),
            primaryActionTitle: primaryActionTitle,
            secondaryActionTitle: secondaryActionTitle,
            preferredWidth: shouldPreserveCurrentWindowPosition ? initialFrame.width : presentation.frame.width,
            maxPanelHeight: presentation.maxHeight,
            minimumHeight: Self.loadingPresentationHeight,
            startCollapsed: true
        )

        // 设置操作回调
        resultState.onPrimaryAction = onPrimaryAction
        resultState.onSecondaryAction = onSecondaryAction

        let actionLayout = preferredActionLayout()
        resultState.setActionLayout(
            actionLayout,
            panelFrame: shouldPreserveCurrentWindowPosition ? resultPanel?.frame : initialFrame
        )
        if !shouldPreserveCurrentWindowPosition {
            resultState.actionRailPreferredCenterYFromTop = presentation.actionRailPreferredCenterYFromTop
        }
        let activeWindow = resultPanel
        resultState.onPinnedChange = { [weak self, weak activeWindow] pinned in
            activeWindow?.isPinned = pinned
            self?.scheduleResultAutoDismissIfNeeded()
        }
        resultState.onClose = { [weak self] in
            if let onResultWindowCloseRequested = self?.onResultWindowCloseRequested {
                onResultWindowCloseRequested()
            } else {
                self?.hideResult()
            }
        }

        resultPanel?.alphaValue = 1.0
        resultPanel?.orderFrontRegardless()
    }

    func updateLiveResult(statusText: String, summaryText: String? = nil) {
        guard resultPanel != nil, resultState.phase == .loading else { return }
        resultState.updateLoading(statusText: statusText, summaryText: summaryText)
        // The status line has fixed height. A new token should not re-order the window.
        guard let summaryText, !summaryText.isEmpty else { return }
        if !ensureLoadingExpanded(animated: true) { scheduleStreamLayout() }
    }

    func upsertLiveServiceGroup(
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
        guard resultPanel != nil, resultState.phase == .loading else { return }
        resultState.upsertServiceGroup(
            id: id,
            serviceName: serviceName,
            providerName: providerName,
            contentText: contentText,
            isQueued: isQueued,
            order: order,
            isPrimary: isPrimary,
            isError: isError,
            isStreaming: isStreaming
        )
        if !ensureLoadingExpanded(animated: true) { scheduleStreamLayout() }
    }

    private func scheduleStreamLayout() {
        guard layoutTask == nil else { return }
        layoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled, let self else { return }
            self.layoutTask = nil
            self.updateResultWindowLayout(animated: false)
        }
    }

    var writeTarget: ResultPanelState.WriteTarget { resultState.writeTarget }

    func reportWriteBack(_ outcome: WriteBackOutcome) -> WriteBackOutcome {
        let previous = resultState.extraWriteBackHeight
        let feedback = resultState.reportWriteBack(outcome)
        if previous != resultState.extraWriteBackHeight {
            resultPanel?.minSize = CGSize(width: 460, height: resultState.minPanelHeight)
            updateResultWindowLayout(animated: false)
        }
        return feedback
    }

    func keepPartialResult() {
        layoutTask?.cancel()
        layoutTask = nil
        resultState.keepPartialResult()
        updateResultWindowLayout(animated: true)
    }

    func setResultHovering(_ hovering: Bool) {
        isHoveringResult = hovering
        scheduleResultAutoDismissIfNeeded()
    }

    func setPromptFocused(_ focused: Bool) {
        isPromptFocused = focused
        scheduleResultAutoDismissIfNeeded()
    }

    func showResult(model: ResultPanelModel, anchorRect: CGRect? = nil, preserveCurrentWindowPosition: Bool = false) {
        resultDismissTask?.cancel()
        layoutTask?.cancel()
        layoutTask = nil
        hideProgress()

        let presentation = makeResultPresentation(anchorRect: anchorRect)
        let shouldPreserveCurrentWindowPosition = preserveCurrentWindowPosition && resultPanel?.isVisible == true
        let pinnedByDefault = UserDefaultsStore.shared.bool(for: PreferenceKeys.pinResultWindowWhenDisplayed, default: false)
        let targetWindow = ensureResultWindow(frame: presentation.frame, isPinned: pinnedByDefault)
        var resolvedModel = model
        resolvedModel.isPinned = targetWindow.isPinned
        resolvedModel.onPinnedChange = { [weak self, weak targetWindow] pinned in
            targetWindow?.isPinned = pinned
            self?.scheduleResultAutoDismissIfNeeded()
        }
        let originalOnClose = resolvedModel.onClose
        resolvedModel.onClose = { [weak self] in
            if let onResultWindowCloseRequested = self?.onResultWindowCloseRequested {
                onResultWindowCloseRequested()
            } else {
                originalOnClose()
            }
        }

        let preferredLayout = preferredActionLayout()
        resultState.setActionLayout(
            preferredLayout,
            panelFrame: shouldPreserveCurrentWindowPosition ? targetWindow.frame : presentation.frame
        )
        resultState.preferredWidth = targetWindow.frame.width
        resultState.maxPanelHeight = presentation.maxHeight
        if !shouldPreserveCurrentWindowPosition {
            resultState.actionRailPreferredCenterYFromTop = presentation.actionRailPreferredCenterYFromTop
        }
        resultState.apply(snapshot: resolvedModel)

        var computedTargetHeight = resultState.preferredHeight()
        if preferredLayout == .followMouse {
            let provisionalFrame = clampedResultFrame(
                CGRect(
                    x: targetWindow.frame.minX,
                    y: targetWindow.frame.maxY - computedTargetHeight,
                    width: targetWindow.frame.width,
                    height: computedTargetHeight
                ),
                referenceFrame: targetWindow.frame
            )
            let resolvedEdge = resultState.preferredActionEdge(
                for: preferredLayout,
                panelFrame: provisionalFrame
            )
            resultState.setActionLayout(preferredLayout, resolvedEdge: resolvedEdge)
            resultState.updateHorizontalActionBarAnchor(panelFrame: provisionalFrame)
            computedTargetHeight = resultState.preferredHeight()
        }
        let targetHeight: CGFloat = computedTargetHeight
        let completedMinHeight = resultState.minPanelHeight
        let targetFrame = clampedResultFrame(
            CGRect(
                x: targetWindow.frame.minX,
                y: targetWindow.frame.maxY - targetHeight,
                width: targetWindow.frame.width,
                height: targetHeight
            ),
            referenceFrame: targetWindow.frame
        )

        targetWindow.minSize = CGSize(width: 460, height: completedMinHeight)
        let shouldAnimateTransition = targetWindow.isVisible
        targetWindow.alphaValue = 1.0

        if shouldAnimateTransition {
            targetWindow.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                targetWindow.animator().setFrame(targetFrame, display: true)
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, self.resultPanel === targetWindow, self.resultState.phase == .completed else { return }
                    targetWindow.minSize = CGSize(width: 460, height: self.resultState.minPanelHeight)
                    self.scheduleResultAutoDismissIfNeeded()
                }
            }
        } else {
            targetWindow.setFrame(targetFrame, display: true)
            targetWindow.orderFrontRegardless()
            scheduleResultAutoDismissIfNeeded()
        }
    }

    func hideResult() {
        resultDismissTask?.cancel()
        resultDismissTask = nil
        layoutTask?.cancel()
        layoutTask = nil
        resultPanel?.close()
        resultPanel = nil
        isHoveringResult = false
        isPromptFocused = false
        resultState.clearContent()
        preserveTopAnchorDuringLoadingExpansion = false
    }

    func resetResultWindowFrame() {
        UserDefaultsStore.shared.removeValue(for: PreferenceKeys.resultWindowLastFrame)
    }

    func refreshResultLayout(animated: Bool = true) {
        updateResultWindowLayout(animated: animated)
    }

    func applyResultActionLayoutPreference(animated: Bool = true) {
        guard let resultPanel else { return }
        resultState.setActionLayout(preferredActionLayout(), panelFrame: resultPanel.frame)
        updateResultWindowLayout(animated: animated)
    }

    private func makePanel(frame: CGRect, hidesOnDeactivate: Bool, rootView: AnyView) -> OneclickFloatingPanel {
        let panel = OneclickFloatingPanel(contentRect: frame, hidesOnDeactivate: hidesOnDeactivate)
        panel.contentView = NSHostingView(rootView: rootView)
        return panel
    }

    private func makeResultWindow(frame: CGRect, isPinned: Bool) -> OneclickResultWindow {
        let window = OneclickResultWindow(contentRect: frame, isPinned: isPinned)
        window.onCancel = { [weak self] in self?.resultState.onClose() }
        window.onFrameChanged = { newFrame in
            UserDefaultsStore.shared.saveCodable(newFrame, forKey: PreferenceKeys.resultWindowLastFrame)
        }
        return window
    }

    private func makeResultContentView() -> NSView {
        let hostingView = EdgeToEdgeHostingView(rootView: ResultPanelView(model: resultState).ignoresSafeArea())
        hostingView.autoresizingMask = [.width, .height]
        return hostingView
    }

    private func ensureProgressPanel(anchorPoint: CGPoint) -> OneclickFloatingPanel {
        if let progressPanel {
            if progressPanel.isVisible == false {
                progressPanel.setFrame(makeProgressFrame(size: progressModel.preferredSize, anchorPoint: anchorPoint), display: true)
            }
            progressPanel.alphaValue = 1.0
            return progressPanel
        }

        let panel = makePanel(
            frame: makeProgressFrame(size: progressModel.preferredSize, anchorPoint: anchorPoint),
            hidesOnDeactivate: false,
            rootView: AnyView(FloatingProgressView(model: progressModel))
        )
        progressPanel = panel
        return panel
    }

    private func ensureResultWindow(frame: CGRect, isPinned: Bool) -> OneclickResultWindow {
        if let resultPanel {
            return resultPanel
        }

        let window = makeResultWindow(frame: frame, isPinned: isPinned)
        window.contentView = makeResultContentView()
        resultPanel = window
        return window
    }

    private func makeProgressFrame(size: CGSize, anchorPoint: CGPoint) -> CGRect {
        let fallbackScreen = NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let screenFrame = screenFrame(containing: anchorPoint) ?? fallbackScreen
        let margin: CGFloat = 14
        let horizontalGap: CGFloat = 18
        var originX = anchorPoint.x + horizontalGap
        if originX + size.width > screenFrame.maxX - margin {
            originX = anchorPoint.x - horizontalGap - size.width
        }
        let frame = CGRect(
            x: originX,
            y: anchorPoint.y - size.height * 0.5,
            width: size.width,
            height: size.height
        )
        return clampFrame(frame, within: screenFrame, margin: margin)
    }

    private func updateResultWindowLayout(animated: Bool) {
        guard let resultPanel, resultPanel.isVisible else { return }
        let targetHeight = resultState.preferredHeight()
        let targetFrame = clampedResultFrame(
            CGRect(
                x: resultPanel.frame.minX,
                y: resultPanel.frame.maxY - targetHeight,
                width: resultPanel.frame.width,
                height: targetHeight
            ),
            referenceFrame: resultPanel.frame
        )
        guard abs(resultPanel.frame.height - targetFrame.height) > 1 || abs(resultPanel.frame.minY - targetFrame.minY) > 1 else {
            return
        }

        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                resultPanel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            resultPanel.setFrame(targetFrame, display: true)
        }
    }

    private func ensureLoadingExpanded(animated: Bool) -> Bool {
        guard let resultPanel, resultState.phase == .loading, !resultState.isLoadingExpanded else { return false }

        layoutTask?.cancel()
        layoutTask = nil
        resultState.expandLoadingLayout()
        let targetHeight = resultState.preferredHeight()
        let targetFrame = if preserveTopAnchorDuringLoadingExpansion {
            clampedResultFrame(
                CGRect(
                    x: resultPanel.frame.minX,
                    y: resultPanel.frame.maxY - targetHeight,
                    width: resultPanel.frame.width,
                    height: targetHeight
                ),
                referenceFrame: resultPanel.frame
            )
        } else {
            centeredResultFrame(from: resultPanel.frame, targetHeight: targetHeight)
        }
        let expandedMinHeight = resultState.minPanelHeight

        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                resultPanel.animator().setFrame(targetFrame, display: true)
            } completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.resultPanel === resultPanel, self.resultState.phase == .loading else { return }
                    resultPanel.minSize = CGSize(width: 460, height: expandedMinHeight)
                }
            }
        } else {
            resultPanel.setFrame(targetFrame, display: true)
            resultPanel.minSize = CGSize(width: 460, height: expandedMinHeight)
        }
        return true
    }

    private func scheduleResultAutoDismissIfNeeded() {
        resultDismissTask?.cancel()
        resultDismissTask = nil

        guard resultPanel?.isPinned == false, resultState.phase == .completed,
              !isHoveringResult, !isPromptFocused, resultState.inlinePromptText.isEmpty else { return }

        let seconds = UserDefaults.standard.double(forKey: PreferenceKeys.resultFloatingDisplayDuration)
        guard seconds.isFinite, seconds > 0, seconds <= 86_400 else { return }

        resultDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, self.resultState.inlinePromptText.isEmpty else { return }
            self.hideResult()
        }
    }

    private func makeResultPresentation(anchorRect: CGRect?, preferredHeight: CGFloat? = nil) -> ResultPresentation {
        let fallbackScreen = NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let mouseLocation = NSEvent.mouseLocation
        let selectionAnchor = anchorRect?.isEmpty == false
            ? CGPoint(x: anchorRect!.maxX, y: anchorRect!.midY)
            : nil
        let mouseAnchor = screenFrame(containing: mouseLocation) != nil ? mouseLocation : (selectionAnchor ?? mouseLocation)
        let screenFrame = screenFrame(containing: mouseLocation)
            ?? screenFrame(containing: anchorRect)
            ?? screenFrame(containing: selectionAnchor ?? mouseAnchor)
            ?? fallbackScreen
        let margin: CGFloat = 16
        let positionMode = ResultWindowPositionMode(
            rawValue: UserDefaultsStore.shared.string(
                for: PreferenceKeys.resultWindowPositionMode,
                default: ResultWindowPositionMode.mouseRight.rawValue
            )
        ) ?? .mouseRight
        let maxHeightOption = ResultWindowMaxHeightOption(
            rawValue: UserDefaults.standard.integer(forKey: PreferenceKeys.resultWindowMaxHeightPercentage)
        ) ?? .percent60
        let actionLayout = preferredActionLayout()
        let storedFrame = UserDefaultsStore.shared.loadCodable(CGRect.self, forKey: PreferenceKeys.resultWindowLastFrame, default: .zero)
        let hasStoredFrame = !storedFrame.equalTo(.zero)
        let minimumPanelHeight: CGFloat = preferredHeight == nil ? ResultPanelState.completedMinimumHeight : 168
        let defaultPanelHeight = preferredHeight ?? 360
        let maxHeight = max(260, floor(screenFrame.height * maxHeightOption.ratio))
        let minWidth: CGFloat = actionLayout.usesSideRail ? 560 : 460
        let maxWidth = min(860, screenFrame.width - margin * 2)
        let defaultWidth: CGFloat = actionLayout.usesSideRail ? 560 : 520
        let preferredSize = CGSize(
            width: min(max(hasStoredFrame ? storedFrame.width : defaultWidth, minWidth), maxWidth),
            height: min(max(hasStoredFrame && preferredHeight == nil ? storedFrame.height : defaultPanelHeight, minimumPanelHeight), maxHeight)
        )

        let resolvedAnchorPoint = positionMode == .inputCursorRight
            ? (selectionAnchor ?? mouseAnchor)
            : mouseAnchor
        let resolvedFrame: CGRect
        switch positionMode {
        case .rememberLast where hasStoredFrame:
            resolvedFrame = CGRect(origin: storedFrame.origin, size: preferredSize)
        case .inputCursorRight:
            let horizontalGap: CGFloat = 18
            var originX = resolvedAnchorPoint.x + horizontalGap
            if originX + preferredSize.width > screenFrame.maxX - margin {
                originX = resolvedAnchorPoint.x - horizontalGap - preferredSize.width
            }
            resolvedFrame = CGRect(
                x: originX,
                y: resolvedAnchorPoint.y - preferredSize.height * 0.45,
                width: preferredSize.width,
                height: preferredSize.height
            )
        case .nearMouse:
            resolvedFrame = CGRect(
                x: resolvedAnchorPoint.x + 12,
                y: resolvedAnchorPoint.y - preferredSize.height * 0.5,
                width: preferredSize.width,
                height: preferredSize.height
            )
        case .screenRight:
            resolvedFrame = CGRect(
                x: screenFrame.maxX - preferredSize.width - margin,
                y: screenFrame.midY - preferredSize.height * 0.5,
                width: preferredSize.width,
                height: preferredSize.height
            )
        case .screenCenter:
            resolvedFrame = CGRect(
                x: screenFrame.midX - preferredSize.width * 0.5,
                y: screenFrame.midY - preferredSize.height * 0.5,
                width: preferredSize.width,
                height: preferredSize.height
            )
        case .rememberLast, .mouseRight:
            let horizontalGap: CGFloat = 20
            var originX = resolvedAnchorPoint.x + horizontalGap
            if originX + preferredSize.width > screenFrame.maxX - margin {
                originX = resolvedAnchorPoint.x - horizontalGap - preferredSize.width
            }
            resolvedFrame = CGRect(
                x: originX,
                y: resolvedAnchorPoint.y - preferredSize.height * 0.45,
                width: preferredSize.width,
                height: preferredSize.height
            )
        }

        let clampedFrame = clampFrame(resolvedFrame, within: screenFrame, margin: margin)
        let actionRailPreferredCenterYFromTop = min(
            max(clampedFrame.maxY - resolvedAnchorPoint.y, ResultPanelState.actionRailTopInset),
            clampedFrame.height - ResultPanelState.actionRailBottomInset
        )

        return .init(
            frame: clampedFrame,
            maxHeight: maxHeight,
            actionRailPreferredCenterYFromTop: actionRailPreferredCenterYFromTop
        )
    }

    private func screenFrame(containing anchorRect: CGRect?) -> CGRect? {
        guard let anchorRect else { return nil }
        return NSScreen.screens.first(where: { $0.visibleFrame.intersects(anchorRect) })?.visibleFrame
    }

    private func screenFrame(containing point: CGPoint) -> CGRect? {
        NSScreen.screens.first(where: { $0.visibleFrame.contains(point) })?.visibleFrame
    }

    private func clampFrame(_ frame: CGRect, within visibleFrame: CGRect, margin: CGFloat) -> CGRect {
        let maxX = visibleFrame.maxX - margin - frame.width
        let maxY = visibleFrame.maxY - margin - frame.height
        let clampedX = min(max(frame.minX, visibleFrame.minX + margin), maxX)
        let clampedY = min(max(frame.minY, visibleFrame.minY + margin), maxY)
        return CGRect(x: clampedX, y: clampedY, width: frame.width, height: frame.height)
    }

    private func clampedResultFrame(_ frame: CGRect, referenceFrame: CGRect) -> CGRect {
        let fallbackScreen = NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame ?? frame
        let visibleFrame = screenFrame(containing: referenceFrame) ?? screenFrame(containing: frame) ?? fallbackScreen
        let margin: CGFloat = 16
        let clamped = clampFrame(frame, within: visibleFrame, margin: margin)
        let maxTopY = visibleFrame.maxY - margin
        let topY = min(referenceFrame.maxY, maxTopY)
        let adjustedY = max(visibleFrame.minY + margin, topY - clamped.height)
        return CGRect(x: clamped.minX, y: adjustedY, width: clamped.width, height: clamped.height)
    }

    private func compactResultFrame(from expandedFrame: CGRect, compactHeight: CGFloat) -> CGRect {
        CGRect(
            x: expandedFrame.minX,
            y: expandedFrame.midY - compactHeight * 0.5,
            width: expandedFrame.width,
            height: compactHeight
        )
    }

    private func centeredResultFrame(from referenceFrame: CGRect, targetHeight: CGFloat) -> CGRect {
        let fallbackScreen = NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame ?? referenceFrame
        let visibleFrame = screenFrame(containing: referenceFrame) ?? fallbackScreen
        let frame = CGRect(
            x: referenceFrame.minX,
            y: referenceFrame.midY - targetHeight * 0.5,
            width: referenceFrame.width,
            height: targetHeight
        )
        return clampFrame(frame, within: visibleFrame, margin: 16)
    }

    private func preferredActionLayout() -> ResultWindowActionLayout {
        ResultWindowActionLayout(
            rawValue: UserDefaultsStore.shared.string(
                for: PreferenceKeys.resultWindowActionLayout,
                default: ResultWindowActionLayout.bottomBar.rawValue
            )
        ) ?? .bottomBar
    }
}

private struct ResultPresentation {
    let frame: CGRect
    let maxHeight: CGFloat
    let actionRailPreferredCenterYFromTop: CGFloat
}

private final class EdgeToEdgeHostingView<Content: View>: NSHostingView<Content> {
    private lazy var edgeToEdgeLayoutGuide = NSLayoutGuide()

    required init(rootView: Content) {
        super.init(rootView: rootView)
        addLayoutGuide(edgeToEdgeLayoutGuide)
        NSLayoutConstraint.activate([
            edgeToEdgeLayoutGuide.leadingAnchor.constraint(equalTo: leadingAnchor),
            edgeToEdgeLayoutGuide.trailingAnchor.constraint(equalTo: trailingAnchor),
            edgeToEdgeLayoutGuide.topAnchor.constraint(equalTo: topAnchor),
            edgeToEdgeLayoutGuide.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var safeAreaInsets: NSEdgeInsets {
        NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
    }

    override var safeAreaRect: NSRect {
        frame
    }

    override var safeAreaLayoutGuide: NSLayoutGuide {
        edgeToEdgeLayoutGuide
    }
}

final class OneclickFloatingPanel: NSPanel {
    init(contentRect: NSRect, hidesOnDeactivate: Bool) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        self.hidesOnDeactivate = hidesOnDeactivate
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        animationBehavior = .utilityWindow
        isMovableByWindowBackground = true
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }

    override func resignKey() {
        super.resignKey()
        if hidesOnDeactivate {
            orderOut(nil)
        }
    }
}

final class OneclickResultWindow: NSWindow, NSWindowDelegate {
    var isPinned: Bool {
        didSet {
            updateWindowLevel()
        }
    }

    var onFrameChanged: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?
    private var frameSaveTask: Task<Void, Never>?

    init(contentRect: NSRect, isPinned: Bool) {
        self.isPinned = isPinned
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        delegate = self
        isReleasedWhenClosed = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        animationBehavior = .utilityWindow
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        isMovableByWindowBackground = true
        minSize = CGSize(width: 460, height: ResultPanelState.completedMinimumHeight)
        updateWindowLevel()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    func windowDidMove(_ notification: Notification) {
        scheduleFrameSave()
    }

    func windowDidResize(_ notification: Notification) {
        scheduleFrameSave()
    }

    func windowWillClose(_ notification: Notification) {
        frameSaveTask?.cancel()
        onFrameChanged?(frame)
    }

    private func scheduleFrameSave() {
        frameSaveTask?.cancel()
        frameSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self, self.isVisible else { return }
            self.onFrameChanged?(self.frame)
        }
    }

    private func updateWindowLevel() {
        level = isPinned ? .floating : .normal
    }
}
