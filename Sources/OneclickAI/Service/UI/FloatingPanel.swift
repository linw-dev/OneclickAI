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
    private var returnApplication: FrontmostApplicationInfo?
    private weak var returnWindow: NSWindow?
    private var preserveEdgeDuringLoadingExpansion = false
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
        primaryWriteMode: AIResultHandlingMode? = nil,
        dockAction: ResultDockAction = .copy,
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

        let presentation = makeResultPresentation(
            anchorRect: anchorRect, preferredHeight: Self.loadingPresentationHeight,
            preserve: preserveCurrentWindowPosition
        )
        let pinnedByDefault = UserDefaultsStore.shared.bool(for: PreferenceKeys.pinResultWindowWhenDisplayed, default: false)
        let isPinned = presentation.isContinuation ? (resultPanel?.isPinned ?? pinnedByDefault) : pinnedByDefault
        let actionLayout = preferredActionLayout()
        preserveEdgeDuringLoadingExpansion = presentation.isContinuation || actionLayout == .followMouse
        resultState.configureLoading(
            title: title,
            subtitle: subtitle,
            providerName: providerName,
            summaryText: summaryText,
            statusText: statusText,
            isPinned: isPinned,
            actionLayout: actionLayout,
            primaryWriteMode: primaryWriteMode, dockAction: dockAction,
            primaryActionTitle: primaryActionTitle,
            secondaryActionTitle: secondaryActionTitle,
            preferredWidth: presentation.frame.width,
            maxPanelHeight: presentation.maxHeight,
            minimumHeight: Self.loadingPresentationHeight,
            startCollapsed: true
        )

        // 设置操作回调
        resultState.onPrimaryAction = onPrimaryAction
        resultState.onSecondaryAction = onSecondaryAction

        configureActionDock(for: presentation)
        let initialFrame = preserveEdgeDuringLoadingExpansion
            ? resizedResultFrame(from: presentation.frame, height: Self.compactLoadingHeight)
            : compactResultFrame(from: presentation.frame, compactHeight: Self.compactLoadingHeight)

        if resultPanel == nil {
            let window = makeResultWindow(frame: initialFrame, isPinned: isPinned)
            window.minSize = CGSize(width: 460, height: Self.compactLoadingHeight)
            window.contentView = makeResultContentView()
            resultPanel = window
        } else {
            resultPanel?.minSize = CGSize(width: 460, height: Self.compactLoadingHeight)
            resultPanel?.setFrame(initialFrame, display: true)
            resultPanel?.isPinned = isPinned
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
        enableFocusShortcut()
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

    func beginWrite() -> ResultPanelState.WriteTarget? {
        guard resultState.canUseActionButtons else { return nil }
        let target = writeTarget
        resultState.pendingWrite = target
        scheduleResultAutoDismissIfNeeded()
        return target
    }

    func finishWrite(_ target: ResultPanelState.WriteTarget) {
        guard resultState.pendingWrite == target else { return }
        resultState.pendingWrite = nil
        scheduleResultAutoDismissIfNeeded()
    }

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

        // A completed snapshot belongs to the visible stream even when the caller
        // didn't explicitly request preservation (the common first invocation).
        let presentation = makeResultPresentation(
            anchorRect: anchorRect, preserve: preserveCurrentWindowPosition || resultState.phase == .loading
        )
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

        resultState.preferredWidth = presentation.frame.width
        resultState.maxPanelHeight = presentation.maxHeight
        resultState.apply(snapshot: resolvedModel)
        configureActionDock(for: presentation)
        let targetFrame = resizedResultFrame(from: presentation.frame, height: resultState.preferredHeight())
        let completedMinHeight = resultState.minPanelHeight

        targetWindow.minSize = CGSize(width: 460, height: completedMinHeight)
        let shouldAnimateTransition = presentation.isContinuation
        targetWindow.alphaValue = 1.0
        enableFocusShortcut()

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

    // The example has no selection snapshot, provider or write-back service.
    // Never displace an existing result, including an unfinished follow-up.
    func tryKeyboardExample() -> Bool {
        guard resultPanel == nil else { return false }
        let example = ResultPanelModel.keyboardExample(
            feedback: { [weak self] message in self?.resultState.title = message },
            close: { [weak self] in self?.hideResult() }
        )
        showResult(model: example)
        focusResult()
        return true
    }

    private func enableFocusShortcut() {
        HotkeyManager.shared.setResultFocusHandler { [weak self] in self?.focusResult() }
    }

    func focusResult() {
        guard !NSApp.isHidden, let resultPanel, resultPanel.isVisible, resultPanel.attachedSheet == nil,
              !resultPanel.isKeyWindow else { return }
        returnApplication = FrontmostApplication.current(excludingSelf: true)
        returnWindow = returnApplication == nil ? NSApp.keyWindow : nil
        NSApp.activate(ignoringOtherApps: true)
        resultPanel.makeKeyAndOrderFront(nil)
    }

    private func escapeResult() {
        guard let panel = resultPanel, panel.isKeyWindow else { return }
        let destination = returnApplication
        let previous = returnWindow
        if !panel.isPinned { resultState.onClose() }
        if let destination {
            Task { @MainActor in
                guard NSApp.isActive, NSApp.keyWindow == nil || NSApp.keyWindow === panel else { return }
                _ = await FrontmostApplication.ensureActive(destination)
            }
        } else if let previous, previous.isVisible {
            previous.makeKeyAndOrderFront(nil)
        } else if NSApp.keyWindow == nil || NSApp.keyWindow === panel {
            NSApp.deactivate()
        }
    }

    func hideResult() {
        resultDismissTask?.cancel()
        resultDismissTask = nil
        layoutTask?.cancel()
        layoutTask = nil
        if let panel = resultPanel {
            resultPanel = nil
            HotkeyManager.shared.setResultFocusHandler(nil)
            panel.close()
        }
        returnApplication = nil
        returnWindow = nil
        isHoveringResult = false
        isPromptFocused = false
        resultState.clearContent()
        preserveEdgeDuringLoadingExpansion = false
    }

    func resetResultWindowFrame() {
        UserDefaultsStore.shared.removeValue(for: PreferenceKeys.resultWindowLastFrame)
    }

    func refreshResultLayout(animated: Bool = true) {
        updateResultWindowLayout(animated: animated)
    }

    func applyResultActionLayoutPreference(animated: Bool = true) {
        guard let resultPanel else { return }
        resultState.setActionLayout(
            preferredActionLayout(), panelFrame: resultPanel.frame,
            visibleFrame: resultPanel.screen?.visibleFrame ?? resultPanel.frame, mouseLocation: NSEvent.mouseLocation
        )
        updateResultWindowLayout(animated: animated)
    }

    private func configureActionDock(for presentation: ResultPresentation) {
        guard let pointer = presentation.initialPointer else { return }
        resultState.setActionLayout(
            preferredActionLayout(), panelFrame: presentation.frame,
            visibleFrame: presentation.visibleFrame, mouseLocation: pointer
        )
    }

    private func makePanel(frame: CGRect, hidesOnDeactivate: Bool, rootView: AnyView) -> OneclickFloatingPanel {
        let panel = OneclickFloatingPanel(contentRect: frame, hidesOnDeactivate: hidesOnDeactivate)
        panel.contentView = NSHostingView(rootView: rootView)
        return panel
    }

    private func makeResultWindow(frame: CGRect, isPinned: Bool) -> OneclickResultWindow {
        let window = OneclickResultWindow(contentRect: frame, isPinned: isPinned)
        window.onKeyChange = { [weak self, weak window] focused in
            guard let self, self.resultPanel === window else { return }
            self.resultState.keyboard.focused = focused
            if !focused {
                self.returnApplication = nil
                self.returnWindow = nil
                self.resultState.keyboard.showsHints = false
                self.resultState.keyboard.target = nil
            }
            self.scheduleResultAutoDismissIfNeeded()
        }
        window.onPointerDown = { [weak self] in self?.resultState.keyboard.target = nil }
        window.onModifiers = { [weak self] show in self?.resultState.keyboard.showsHints = show }
        window.onCancel = { [weak self] in self?.escapeResult() }
        window.onKey = { [weak self] event, editing, marked in
            guard let self else { return false }
            return self.resultState.handleKey(
                event, inEditor: editing, hasMarkedText: marked,
                conflicts: { HotkeyManager.shared.conflictsWithGlobalShortcut($0) }, escape: self.escapeResult
            )
        }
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
        let targetFrame = resizedResultFrame(from: resultPanel.frame, height: targetHeight)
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
        let targetFrame = if preserveEdgeDuringLoadingExpansion {
            resizedResultFrame(from: resultPanel.frame, height: targetHeight)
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
              !resultState.keyboard.focused, !isHoveringResult, !isPromptFocused,
              resultState.pendingWrite == nil, resultState.inlinePromptText.isEmpty else { return }

        let seconds = UserDefaults.standard.double(forKey: PreferenceKeys.resultFloatingDisplayDuration)
        guard seconds.isFinite, seconds > 0, seconds <= 86_400 else { return }

        resultDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, self.resultState.inlinePromptText.isEmpty else { return }
            self.hideResult()
        }
    }

    private func makeResultPresentation(
        anchorRect: CGRect?, preferredHeight: CGFloat? = nil, preserve: Bool
    ) -> ResultPresentation {
        let margin: CGFloat = 16
        let maxHeightOption = ResultWindowMaxHeightOption(
            rawValue: UserDefaults.standard.integer(forKey: PreferenceKeys.resultWindowMaxHeightPercentage)
        ) ?? .percent60
        func heightLimit(on screen: CGRect) -> CGFloat {
            min(screen.height - margin * 2, max(260, floor(screen.height * maxHeightOption.ratio)))
        }
        if preserve, let panel = resultPanel, panel.isVisible {
            let screen = panel.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? panel.frame
            return .init(frame: panel.frame, maxHeight: heightLimit(on: screen), visibleFrame: screen, initialPointer: nil)
        }

        let fallbackScreen = NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let mouseLocation = NSEvent.mouseLocation
        let selectionAnchor = anchorRect.flatMap { $0.isEmpty ? nil : CGPoint(x: $0.maxX, y: $0.midY) }
        let mouseAnchor = screenFrame(containing: mouseLocation) != nil ? mouseLocation : (selectionAnchor ?? mouseLocation)
        let positionMode = ResultWindowPositionMode(
            rawValue: UserDefaultsStore.shared.string(
                for: PreferenceKeys.resultWindowPositionMode,
                default: ResultWindowPositionMode.mouseRight.rawValue
            )
        ) ?? .mouseRight
        let actionLayout = preferredActionLayout()
        let storedFrame = UserDefaultsStore.shared.loadCodable(CGRect.self, forKey: PreferenceKeys.resultWindowLastFrame, default: .zero)
        let hasStoredFrame = !storedFrame.equalTo(.zero)
        let resolvedAnchorPoint = positionMode == .inputCursorRight ? (selectionAnchor ?? mouseAnchor) : mouseAnchor
        let storedScreen = positionMode == .rememberLast && hasStoredFrame ? screenFrame(containing: storedFrame) : nil
        let screenFrame = storedScreen ?? screenFrame(containing: resolvedAnchorPoint)
            ?? screenFrame(containing: anchorRect) ?? screenFrame(containing: mouseAnchor) ?? fallbackScreen
        let minimumPanelHeight: CGFloat = preferredHeight == nil ? ResultPanelState.completedMinimumHeight : 168
        let defaultPanelHeight = preferredHeight ?? 360
        let maxHeight = heightLimit(on: screenFrame)
        let minWidth: CGFloat = actionLayout.usesSideRail ? 560 : 460
        let maxWidth = min(860, screenFrame.width - margin * 2)
        let defaultWidth: CGFloat = actionLayout.usesSideRail ? 560 : 520
        // Dock against the shortest expanded size, never the 62-point progress strip or
        // a previous answer's height. The same coordinates also fit a short final answer.
        let savedHeight = hasStoredFrame && preferredHeight == nil ? storedFrame.height : defaultPanelHeight
        let preferredSize = CGSize(
            width: min(max(hasStoredFrame ? storedFrame.width : defaultWidth, minWidth), maxWidth),
            height: actionLayout == .followMouse
                ? ResultPanelState.completedMinimumHeight
                : min(max(savedHeight, minimumPanelHeight), maxHeight)
        )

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
            let x = resolvedAnchorPoint.x + 12
            resolvedFrame = CGRect(
                x: x + preferredSize.width <= screenFrame.maxX - margin ? x : resolvedAnchorPoint.x - preferredSize.width - 12,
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
        return .init(frame: clampedFrame, maxHeight: maxHeight, visibleFrame: screenFrame, initialPointer: mouseLocation)
    }

    private func screenFrame(containing anchorRect: CGRect?) -> CGRect? {
        guard let anchorRect else { return nil }
        return screenFrame(containing: CGPoint(x: anchorRect.midX, y: anchorRect.midY))
            ?? NSScreen.screens.first(where: { $0.visibleFrame.intersects(anchorRect) })?.visibleFrame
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

    private func resizedResultFrame(from frame: CGRect, height: CGFloat) -> CGRect {
        let visible = screenFrame(containing: frame) ?? NSScreen.main?.visibleFrame ?? frame
        return ResultActionDock.resizedFrame(
            from: frame, height: height, dock: resultState.actionDock,
            bounds: visible.insetBy(dx: 16, dy: 16)
        )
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
                default: ResultWindowActionLayout.followMouse.rawValue
            )
        ) ?? .followMouse
    }
}

private struct ResultPresentation {
    let frame: CGRect
    let maxHeight: CGFloat
    let visibleFrame: CGRect
    let initialPointer: CGPoint?

    var isContinuation: Bool { initialPointer == nil }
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
    var onKeyChange: ((Bool) -> Void)?
    var onPointerDown: (() -> Void)?
    var onModifiers: ((Bool) -> Void)?
    var onKey: ((NSEvent, Bool, Bool) -> Bool)?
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

    func windowDidBecomeKey(_ notification: Notification) { onKeyChange?(true) }
    func windowDidResignKey(_ notification: Notification) { onKeyChange?(false) }

    // Keep the responder boundary here. No system event tap or global
    // interception of plain text, and no action when another window is key.
    private func handleResultEvent(_ event: NSEvent) -> Bool {
        guard isKeyWindow, attachedSheet == nil, event.window === self, event.type == .keyDown else { return false }
        let editor = firstResponder as? NSTextView
        return onKey?(event, editor?.isEditable == true, editor?.hasMarkedText() == true) == true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        handleResultEvent(event) || super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { onPointerDown?() }
        if event.type == .flagsChanged, isKeyWindow { onModifiers?(event.modifierFlags.contains(.command)) }
        if !handleResultEvent(event) { super.sendEvent(event) }
    }

    override func cancelOperation(_ sender: Any?) {
        guard (firstResponder as? NSTextView)?.hasMarkedText() != true else { return }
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
