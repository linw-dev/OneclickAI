import AppKit
import Foundation

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var selectedSettingsTab: SettingsTab = .general
    @Published var generalSection: GeneralSettingsSection = .permissions
    @Published var selectedAgentSettingsID: UUID?
    @Published var agentSettingsSection: AgentSettingsSection = .profile
    @Published var selectedAgentProviderID: UUID?
    @Published var selectedProviderSettingsID: UUID?
    @Published var showingApplicationPreview = true
    @Published var selectedApplicationSettingsBundleIdentifier: String?
    @Published var selectedWorkflowSettingsID: UUID?
    @Published var lastStatusMessage = tr("准备就绪")
    @Published var hasAccessibilityPermission = false
    @Published var inputMonitoringPermissionStatus: InputMonitoringPermissionStatus = .unknown
    @Published var isProcessing = false

    @Published private(set) var permissionTarget: FrontmostApplicationInfo?
    @Published private(set) var hasFullAccessibility = false
    private let coach = PermissionCoachController()

    var accessibilityStatus: String {
        if permissionTarget != nil { return tr("需单独允许") }
        if !hasAccessibilityPermission { return tr("未授权") }
        return hasFullAccessibility ? tr("已授权") : tr("部分应用")
    }

    private let accessibilityHelper = AccessibilityHelper.shared
    private let inputMonitoringHelper = InputMonitoringPermissionHelper.shared
    private let hotkeyManager = HotkeyManager.shared
    private let floatingPanel = FloatingPanel.shared
    private let replacementService = TextReplacementService.shared
    private let agentManager = AIAgentManager.shared
    private let autoSelectionManager = AutoSelectionManager.shared
    private let resultHandlingManager = ResultHandlingManager.shared
    private let customWorkflowManager = CustomWorkflowManager.shared
    private let serviceRegistry = AIServiceRegistry.shared
    private let historyStore = HistoryStore.shared

    private var didBootstrap = false
    private var isSelectionProcessingInFlight = false
    private var activeExecutionTask: Task<AIServiceExecutionBundle, Error>?
    private var currentProcessingCancellationRequested = false

    private init() {}

    static var landingTab: SettingsTab {
        Bundle.main.bundleIdentifier == "com.oneclickai.preview.actions" ? .actions : .general
    }

    func bootstrap() {
        guard !didBootstrap else { return }
        didBootstrap = true
        Task {
            await serviceRegistry.migrateIfNeeded()
            await customWorkflowManager.migrateIfNeeded()
        }
        applyAppearancePreference()
        ActionPaletteController.shared.onPresentationChange = { [weak self] presented in
            self?.hotkeyManager.setPalettePresented(presented)
        }
        hotkeyManager.onOpenPalette = { [weak self] in
            self?.openPalette(for: FrontmostApplication.current(excludingSelf: true))
        }
        hotkeyManager.onTrigger = { [weak self] target, application in
            guard !ActionPaletteController.shared.isVisible else { return }
            let recorder = self?.historyStore.recorder
            Task { @MainActor in
                guard !ActionPaletteController.shared.isVisible else { return }
                await self?.processSelection(in: application, triggerTarget: target, recorder: recorder, fromShortcut: true)
            }
        }
        floatingPanel.onResultWindowCloseRequested = { [weak self] in
            self?.handleResultWindowCloseRequest()
        }
        floatingPanel.onActionExecutedDuringLoading = { [weak self] in
            self?.handleActionExecutedDuringLoading()
        }
        hotkeyManager.start()
        refreshPermissionStatus(reloadHotkeyRegistration: false)
        let launch = Self.launchPresentation(
            store: .shared, settingsRequested: CommandLine.arguments.contains("--settings") || CommandLine.arguments.contains("--actions"),
            hasShortcuts: hotkeyManager.configuredShortcuts.hasAny, needsPermissionGuide: needsPermissionGuide
        )
        switch launch {
        case .menuBar:
            break
        case .settings(let offerAccessibility):
            // Keep settings available behind the optional, nonmodal guide.
            openSettings(CommandLine.arguments.contains("--actions") ? .actions : Self.landingTab)
            if offerAccessibility { PermissionGuideWindowController.shared.show(firstLaunch: true) }
        case .shortcutGuide:
            presentPermissionGuideIfNeeded()
        }
    }

    enum LaunchPresentation: Equatable {
        case menuBar, settings(offerAccessibility: Bool), shortcutGuide
    }

    static func launchPresentation(
        store: UserDefaultsStore, settingsRequested: Bool, hasShortcuts: Bool, needsPermissionGuide: Bool
    ) -> LaunchPresentation {
        // Reuse the existing first-open marker so an upgrade never repeats onboarding.
        let firstOpen = !store.bool(for: PreferenceKeys.didLaunch, default: false)
        if firstOpen { store.set(true, for: PreferenceKeys.didLaunch) }
        if firstOpen && !hasShortcuts {
            return .settings(offerAccessibility: needsPermissionGuide)
        }
        if settingsRequested { return .settings(offerAccessibility: false) }
        return hasShortcuts && needsPermissionGuide ? .shortcutGuide : .menuBar
    }

    func refreshAccessibilityPermission(prompt: Bool) {
        let allowed = accessibilityHelper.refreshPermission(
            prompt: prompt, targetBundleIdentifier: permissionTarget?.bundleIdentifier
        )
        publishAccessibilityStatus(allowed: allowed)
    }

    private func publishAccessibilityStatus(allowed: Bool) {
        hasAccessibilityPermission = accessibilityHelper.isTrusted
        hasFullAccessibility = accessibilityHelper.isTrustedForAllApplications
        if allowed { permissionTarget = nil }
    }

    func refreshPermissionStatus(reloadHotkeyRegistration: Bool) {
        refreshAccessibilityPermission(prompt: false)
        inputMonitoringPermissionStatus = inputMonitoringHelper.refreshStatus()
        if reloadHotkeyRegistration {
            hotkeyManager.refreshRegistration()
        }
    }

    func requestAccessibilityPermissionFromGuide() {
        PermissionGuideWindowController.shared.yieldForPermissionPrompt()
        refreshAccessibilityPermission(prompt: true)

        guard hasAccessibilityPermission && permissionTarget == nil else {
            lastStatusMessage = tr("请在系统设置中允许 OneclickAI 访问需要处理文字的应用。")
            beginPermissionCoach()
            if AccessibilityHelper.supportsTargetedAccess { accessibilityHelper.openAccessibilitySettings() }
            return
        }

        refreshPermissionStatus(reloadHotkeyRegistration: true)
        presentPermissionGuideIfNeeded()
    }

    private func beginPermissionCoach() {
        let target = permissionTarget?.bundleIdentifier
        coach.start(kind: .accessibility(modern: AccessibilityHelper.supportsTargetedAccess), isGranted: { [weak self] in
            guard let self else { return false }
            return self.accessibilityHelper.refreshPermission(prompt: false, targetBundleIdentifier: target)
        }, onGranted: { [weak self] in
            guard let self else { return }
            // The coach just confirmed this exact target on the main actor.
            // Do not re-read a potentially different permission before updating UI.
            guard self.permissionTarget?.bundleIdentifier == target else { return }
            self.publishAccessibilityStatus(allowed: true)
            self.inputMonitoringPermissionStatus = self.inputMonitoringHelper.refreshStatus()
            self.hotkeyManager.refreshRegistration()
            if !self.needsPermissionGuide {
                self.lastStatusMessage = tr("已授权")
                PermissionGuideWindowController.shared.close()
            }
        })
    }

    func endPermissionGuide() {
        coach.stop()
        permissionTarget = nil
    }

    func requestInputMonitoringPermissionFromGuide() {
        beginInputMonitoringSetup(.request)
    }

    func openInputMonitoringSettingsFromGuide() {
        beginInputMonitoringSetup(.openSettings)
    }

    private func beginInputMonitoringSetup(_ action: InputMonitoringPermissionHelper.Action) {
        guard hotkeyManager.requiresFnEventTap else { return }
        coach.stop()
        PermissionGuideWindowController.shared.yieldForPermissionPrompt()
        let status = inputMonitoringHelper.begin(action) {
            coach.start(kind: .inputMonitoring, isGranted: { [weak self] in
                guard let self else { return false }
                guard self.hotkeyManager.requiresFnEventTap else {
                    self.coach.stop()
                    return false
                }
                return self.inputMonitoringHelper.refreshStatus() == .granted
            }, onGranted: { [weak self] in
                self?.didGrantInputMonitoring()
            })
        }
        if status == .granted {
            didGrantInputMonitoring()
        } else {
            inputMonitoringPermissionStatus = status
            lastStatusMessage = tr("请在系统设置中打开 OneclickAI 的输入监控开关。")
        }
    }

    private func didGrantInputMonitoring() {
        inputMonitoringPermissionStatus = .granted
        refreshAccessibilityPermission(prompt: false)
        hotkeyManager.refreshRegistration()
        lastStatusMessage = needsPermissionGuide ? permissionGuideStatusMessage : tr("监控键盘输入权限已授权")
        if !needsPermissionGuide { PermissionGuideWindowController.shared.close() }
    }

    func openAccessibilitySettingsFromGuide() {
        PermissionGuideWindowController.shared.yieldForPermissionPrompt()
        refreshAccessibilityPermission(prompt: false)
        if !hasAccessibilityPermission || permissionTarget != nil { beginPermissionCoach() }
        accessibilityHelper.openAccessibilitySettings()
    }

    func recheckPermissionsFromGuide() {
        refreshPermissionStatus(reloadHotkeyRegistration: true)
        if needsPermissionGuide {
            lastStatusMessage = permissionGuideStatusMessage
        } else {
            lastStatusMessage = accessibilityStatus
            PermissionGuideWindowController.shared.close()
        }
    }

    func refreshPermissionsOnActivation() {
        let guide = PermissionGuideWindowController.shared
        let previous = inputMonitoringPermissionStatus
        refreshPermissionStatus(reloadHotkeyRegistration: false)
        // The floating card can be launched from General with no guide window.
        // Retry Fn on return even if the card was dismissed or timed out.
        if requiresKeyboardInputPermissionGuidance &&
            (guide.isVisible || (previous != .granted && inputMonitoringPermissionStatus == .granted)) {
            hotkeyManager.refreshRegistration()
        }
        // Returning from System Settings should never reopen a dismissed guide.
        if guide.isVisible && !needsPermissionGuide { guide.close() }
    }

    var needsPermissionGuide: Bool {
        permissionTarget != nil || !hasAccessibilityPermission || requiresKeyboardInputPermissionGuidance
    }

    var requiresKeyboardInputPermissionGuidance: Bool {
        hotkeyManager.requiresFnEventTap && !hotkeyManager.isFnEventTapEnabled
    }

    func presentPermissionGuideIfNeeded() {
        if needsPermissionGuide {
            lastStatusMessage = permissionGuideStatusMessage
            PermissionGuideWindowController.shared.show()
        } else {
            PermissionGuideWindowController.shared.close()
        }
    }

    private var permissionGuideStatusMessage: String {
        if let target = permissionTarget { return tr("请允许 OneclickAI 访问 \(target.displayName)。") }
        if !hasAccessibilityPermission && requiresKeyboardInputPermissionGuidance {
            return tr("请先授予辅助功能权限，并检查键盘输入监控权限")
        }
        if !hasAccessibilityPermission {
            return tr("请先授予辅助功能权限")
        }
        return hotkeyManager.lastRegistrationMessage
    }

    func openPalette(for target: FrontmostApplicationInfo?, manual: Bool = false,
                     preferred: ExecutionTriggerTarget? = nil, instruction: String? = nil) {
        let palette = ActionPaletteController.shared
        if palette.isVisible { palette.dismiss(); return }
        guard !isProcessing, !isSelectionProcessingInFlight else {
            floatingPanel.showHint(text: tr("正在处理，请等待或先取消本次请求"))
            return
        }
        StatusBarController.shared.closePopover()
        let application = target ?? .manualInput
        var plans: [ExecutionTriggerTarget: SelectionPlan] = [:]
        let items = StatusCommandCatalog.current(for: target).commands.compactMap { command -> ActionPaletteItem? in
            let trigger: ExecutionTriggerTarget
            switch command.id {
            case .agent(let id): trigger = .agent(id)
            case .workflow(let id): trigger = .workflow(id)
            default: return nil
            }
            guard let plan = try? selectionPlan(in: application, trigger: trigger),
                  (try? plan.action.validate()) != nil else { return nil }
            plans[trigger] = plan
            return .init(target: trigger, title: command.title, symbol: command.symbol,
                         keywords: command.keywords, destination: plan.destination, output: plan.output.displayName)
        }
        palette.present(application: target?.displayName ?? tr("手动输入"), items: items, manual: manual || target == nil,
                        preferred: preferred, instruction: instruction, allowsSelection: target != nil,
                        onRun: { [weak self, plans] trigger, input, instruction in
            guard let self, let expected = plans[trigger] else { return }
            guard input != nil || target != nil else {
                self.floatingPanel.showHint(text: tr("请先在其他应用中选中文本"))
                return
            }
            let recorder = input == nil ? self.historyStore.recorder : nil
            Task { @MainActor in
                await self.processSelection(in: application, triggerTarget: trigger, recorder: recorder,
                                            fromShortcut: true, expected: expected, input: input, instruction: instruction)
            }
        }, onSettings: { [weak self] in self?.openSettings(.actions) })
    }

    private func processSelection(
        in application: FrontmostApplicationInfo,
        triggerTarget: ExecutionTriggerTarget?,
        recorder: HistoryStore.Recorder?,
        fromShortcut: Bool = false,
        expected: SelectionPlan? = nil, input: String? = nil, instruction: String? = nil
    ) async {
        guard !isSelectionProcessingInFlight else {
            floatingPanel.showHint(text: tr("正在处理，请等待或先取消本次请求"))
            return
        }
        isSelectionProcessingInFlight = true
        defer { isSelectionProcessingInFlight = false }
        let position = UserDefaults.standard.string(forKey: PreferenceKeys.resultWindowPositionMode)
        var accessDenied = false
        var missingSelection = false
        do {
            let resolve = { @MainActor () throws(SelectionPlan.Failure) -> SelectionPlan in
                try self.selectionPlan(in: application, trigger: triggerTarget)
                    .prepared(expected: expected, manual: input != nil, instruction: instruction)
            }
            let (action, selection) = try await SelectionPlan.capture(
                resolve: resolve,
                activate: {
                    if input != nil { return true }
                    self.refreshAccessibilityPermission(prompt: false)
                    guard self.accessibilityHelper.hasAccess(to: application.bundleIdentifier) else {
                        accessDenied = true
                        return false
                    }
                    return await FrontmostApplication.ensureActive(application)
                },
                read: { mode, fullText in
                    if let input { return try? SelectionSnapshot.manual(input) }
                    let snapshot = await self.accessibilityHelper.captureSelection(
                        in: application, autoSelectionMode: mode, includeFullText: fullText,
                        needsAnchor: position == ResultWindowPositionMode.inputCursorRight.rawValue
                    )
                    accessDenied = snapshot == nil && self.accessibilityHelper.lastSelectionAccessDenied
                    missingSelection = snapshot == nil && !accessDenied
                    return snapshot
                }
            )
            // Resolve focus once, after selection capture and before any provider work.
            let focusResult = selection.isManualInput || (fromShortcut
                && UserDefaults.standard.bool(forKey: PreferenceKeys.resultKeyboardFirst)
                && FrontmostApplication.isCurrent(selection.application))
            switch action {
            case .workflow(let workflow, let mode):
                await executeCustomWorkflowProcessing(
                    selection: selection, workflow: workflow, recorder: recorder, resultHandlingMode: mode,
                    focusResult: focusResult
                )
            case .agent(let configuration):
                await executeAgent(selection: selection, configuration: configuration, recorder: recorder, focusResult: focusResult)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if missingSelection && expected != nil && FrontmostApplication.isCurrent(application) {
                // An empty selection is not permission to substitute clipboard contents.
                Task { @MainActor [weak self] in self?.openPalette(for: application, manual: true, preferred: triggerTarget, instruction: instruction) }
            } else if accessDenied && (application.bundleIdentifier == "unknown.bundle.identifier" || application.bundleIdentifier.isEmpty) {
                showSelectionFailure(.init(tr("无法识别目标应用。请重新选中文字后再试。")), in: application)
            } else if accessDenied && accessibilityHelper.hasAccess(to: application.bundleIdentifier) {
                showSelectionFailure(.init(tr("目标应用拒绝访问。请检查系统设置中的权限。")), in: application)
            } else if accessDenied && AccessibilityHelper.supportsTargetedAccess {
                coach.stop()
                permissionTarget = application
                presentPermissionGuideIfNeeded()
            } else if input == nil && error.settings == nil && !hasAccessibilityPermission {
                presentPermissionGuideIfNeeded()
            } else {
                showSelectionFailure(error, in: application)
            }
        }
    }

    private func selectionPlan(
        in application: FrontmostApplicationInfo, trigger: ExecutionTriggerTarget?
    ) throws(SelectionPlan.Failure) -> SelectionPlan {
        let autoSelection = autoSelectionManager.mode(for: application)
        let mode = resultHandlingManager.mode(for: application)
        if case .workflow(let id) = trigger {
            if let issue = customWorkflowManager.blockingIssue {
                throw .init(issue.localizedDescription, settings: .workflows)
            }
            guard let workflow = customWorkflowManager.workflows.first(where: { $0.id == id }) else {
                throw .init(tr("指定的工作流不存在，请前往工作流页检查配置"), settings: .workflows)
            }
            return .init(action: .workflow(workflow, mode.overridden(by: workflow.outputMode)), autoSelection: autoSelection)
        }
        if agentManager.isDamaged {
            throw .init(tr("无法读取 Agent 配置，已暂停调用。"), settings: .agents)
        }
        // Explicit menu choices don't require a shortcut. Never fall back to
        // a different Agent if the selected one was removed.
        let agent = if case .agent(let id) = trigger {
            agentManager.agents.first { $0.id == id }
        } else {
            agentManager.agent(for: application)
        }
        guard let agent else {
            if trigger != nil { throw .init(tr("原 Agent 已删除，请重新选择 Agent"), settings: .agents) }
            throw .init(tr("请先在 Agent 页启用全局快捷键，或在当前应用里新增快捷键规则"), settings: .applications)
        }
        let configuration = try providerConfiguration(for: agent, mode: mode.overridden(by: agent.outputMode))
        return .init(action: .agent(configuration), autoSelection: autoSelection)
    }

    private func showSelectionFailure(_ failure: SelectionPlan.Failure, in application: FrontmostApplicationInfo) {
        lastStatusMessage = failure.message
        floatingPanel.showHint(text: failure.message)
        switch failure.settings {
        case .applications: openApplicationSettings(for: applicationPreset(for: application))
        case .workflows: openWorkflowSettings(focusing: failure.workflowID)
        case let tab?: openSettings(tab)
        case nil: break
        }
    }

    func tryResultKeyboard() -> Bool {
        !isProcessing && !isSelectionProcessingInFlight && floatingPanel.tryKeyboardExample()
    }

    private func handleResultWindowCloseRequest() {
        if isProcessing {
            cancelCurrentProcessing()
        } else {
            floatingPanel.hideResult()
        }
    }

    private func writeAction(_ mode: AIResultHandlingMode, selection: SelectionSnapshot) -> ((String) -> Void)? {
        guard !selection.isManualInput else { return nil }
        return { [weak self] text in
            guard !text.isEmpty, let target = self?.floatingPanel.beginWrite() else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.floatingPanel.finishWrite(target) }
                let isCurrent: @MainActor () -> Bool = { self.floatingPanel.writeTarget == target }
                guard isCurrent() else { return }
                let outcome = await self.replacementService.applyResult(
                    text, mode: mode, snapshot: selection, manual: true, isCurrent: isCurrent
                )
                guard isCurrent() else { return }
                let feedback = self.floatingPanel.reportWriteBack(outcome)
                self.lastStatusMessage = feedback.message
                self.floatingPanel.showHint(text: feedback.message)
            }
        }
    }

    private func handleActionExecutedDuringLoading() {
        guard isProcessing else { return }
        currentProcessingCancellationRequested = true
        activeExecutionTask?.cancel()
        lastStatusMessage = tr("已取消当前处理")
        floatingPanel.hideProgress()
        floatingPanel.keepPartialResult()
    }

    private func finishCancellation() {
        // User-initiated cancellation already updated the UI. A newer manual
        // write may have finished while the provider was winding down.
        guard !currentProcessingCancellationRequested else { return }
        floatingPanel.hideResult()
        lastStatusMessage = tr("已取消当前处理")
        floatingPanel.hideProgress()
    }

    func cancelCurrentProcessing() {
        currentProcessingCancellationRequested = true
        activeExecutionTask?.cancel()
        activeExecutionTask = nil
        isProcessing = false
        lastStatusMessage = tr("已取消当前处理")
        floatingPanel.hideResult()
        floatingPanel.hideProgress()
    }

    private func executeAgent(
        selection: SelectionSnapshot, configuration: ProviderQuery.Configuration,
        recorder: HistoryStore.Recorder?, preserveCurrentWindowPosition: Bool = false, focusResult: Bool = false
    ) async {
        if selection.processed.shouldIgnore {
            lastStatusMessage = selection.processed.ignoreReason ?? tr("该选中文本已被忽略")
            floatingPanel.showHint(text: lastStatusMessage)
            return
        }

        let query = ProviderQuery(configuration)
        let agent = query.agent
        let resultHandlingMode = configuration.mode
        isProcessing = true
        currentProcessingCancellationRequested = false
        let clipboardVersion = resultHandlingMode.clipboardVersion()
        let usesLargeWindowDuringProcessing = preserveCurrentWindowPosition || resultHandlingMode == .showFloatingPanel
        if usesLargeWindowDuringProcessing {
            let loadingActions = loadingActionTitles(for: resultHandlingMode)
            let loadingHeader = loadingHeaderMetadata(for: query.services, useParallelQuery: query.compares)
            floatingPanel.beginLiveResult(
                title: agent.name,
                subtitle: loadingHeader.serviceName,
                providerName: loadingHeader.providerName,
                summaryText: String(selection.processed.text.prefix(180)),
                statusText: processingStatusText(for: query),
                primaryWriteMode: selection.isManualInput ? nil : resultHandlingMode.manualActions.primary, dockAction: agent.dockAction,
                primaryActionTitle: loadingActions.primary,
                secondaryActionTitle: loadingActions.secondary,
                onPrimaryAction: writeAction(resultHandlingMode.manualActions.primary, selection: selection),
                onSecondaryAction: writeAction(resultHandlingMode.manualActions.secondary, selection: selection),
                anchorRect: selection.preferredResultWindowAnchorBounds,
                preserveCurrentWindowPosition: preserveCurrentWindowPosition
            )
            if focusResult { floatingPanel.focusResult() }
        } else {
            floatingPanel.hideResult()
            let initialProgressText = query.duplicateCount > 0
                ? tr("已合并 \(query.duplicateCount) 个重复服务配置")
                : "\(agent.name) · \(selection.application.displayName)"
            floatingPanel.showProgress(text: initialProgressText)
        }
        defer {
            isProcessing = false
            activeExecutionTask = nil
        }

        do {
            let executionBundle = try await runQuery(
                query, text: selection.processed.text, inWindow: usesLargeWindowDuringProcessing
            )
            guard !currentProcessingCancellationRequested else { return }
            let executionResult = executionBundle.primary

            let outcome = await deliver(executionResult.applyText, mode: resultHandlingMode,
                                        selection: selection, clipboardVersion: clipboardVersion)
            guard !currentProcessingCancellationRequested else { return }

            lastStatusMessage = statusMessage(for: resultHandlingMode, outcome: outcome)
            recorder?.add(
                .init(
                    id: UUID(),
                    createdAt: Date(),
                    applicationName: selection.application.displayName,
                    bundleIdentifier: selection.application.bundleIdentifier,
                    agentName: agent.name,
                    serviceName: executionResult.service.displayName,
                    sourceText: selection.rawText,
                    outputText: executionResult.applyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? executionResult.displayText : executionResult.applyText,
                    detectedLanguage: selection.processed.detectedLanguage,
                    autoApplied: outcome == .confirmed && resultHandlingMode != .copyResult,
                    notes: [
                        tr("完成动作：\(resultHandlingMode.displayName)"),
                        resultHandlingMode != .showFloatingPanel && outcome != .confirmed ? lastStatusMessage : nil,
                        selection.autoSelectedMode.map { tr("已自动选中\($0.displayName)") },
                        selection.processed.wasNormalized ? tr("已执行驼峰/下划线拆分") : nil,
                    ]
                    .compactMap { $0 }
                    .joined(separator: " · ")
                )
            )
            if outcome != .confirmed {
                floatingPanel.showResult(
                    model: resultPanelModel(
                        agent: agent,
                        executionBundle: executionBundle,
                        handlingMode: resultHandlingMode,
                        writeBack: resultHandlingMode == .showFloatingPanel || resultHandlingMode == .copyResult ? nil : outcome,
                        selection: selection
                    ),
                    anchorRect: selection.preferredResultWindowAnchorBounds,
                    preserveCurrentWindowPosition: preserveCurrentWindowPosition
                )
            } else {
                floatingPanel.hideResult()
                floatingPanel.hideProgress()
                floatingPanel.showHint(text: lastStatusMessage)
            }
        } catch is CancellationError {
            finishCancellation()
        } catch {
            guard !currentProcessingCancellationRequested else { return }
            lastStatusMessage = error.localizedDescription
            floatingPanel.showResult(
                model: .init(
                    title: tr("处理失败"),
                    subtitle: selection.application.displayName,
                    text: error.localizedDescription,
                    statusText: tr("请求失败"),
                    statusSymbol: "exclamationmark.triangle.fill",
                    primaryActionTitle: tr("关闭"),
                    onPrimaryAction: { [weak self] _ in
                        self?.floatingPanel.hideResult()
                    },
                    secondaryActionTitle: nil,
                    onSecondaryAction: nil,
                    onClose: { [weak self] in
                        self?.floatingPanel.hideResult()
                    },
                    serviceGroups: []
                ),
                anchorRect: selection.preferredResultWindowAnchorBounds,
                preserveCurrentWindowPosition: preserveCurrentWindowPosition
            )
        }
    }

    private func executeCustomWorkflowProcessing(
        selection: SelectionSnapshot, workflow: CustomWorkflow,
        recorder: HistoryStore.Recorder?, resultHandlingMode: AIResultHandlingMode, focusResult: Bool
    ) async {
        let workflowService = CustomWorkflowService(workflow: workflow)
        let placeholderService = AIServiceConfig.workflowPlaceholder(for: workflow)
        let clipboardVersion = resultHandlingMode.clipboardVersion()
        let usesLargeWindowDuringProcessing = resultHandlingMode == .showFloatingPanel
        isProcessing = true
        currentProcessingCancellationRequested = false

        if usesLargeWindowDuringProcessing {
            // A workflow can map different values for display and write-back.
            // Wait for the completed snapshot to install both actions.
            floatingPanel.beginLiveResult(
                title: workflow.resolvedName,
                subtitle: placeholderService.displayName,
                providerName: tr("工作流调用"),
                summaryText: String(selection.processed.text.prefix(180)),
                statusText: tr("正在执行工作流…"),
                anchorRect: selection.preferredResultWindowAnchorBounds
            )
            if focusResult { floatingPanel.focusResult() }
            floatingPanel.upsertLiveServiceGroup(
                id: placeholderService.id,
                serviceName: placeholderService.displayName,
                providerName: tr("工作流调用"),
                contentText: "",
                order: 0,
                isPrimary: false,
                isError: false,
                isStreaming: true
            )
        } else {
            floatingPanel.hideResult()
            floatingPanel.showProgress(text: "\(workflow.resolvedName) · \(selection.application.displayName)")
        }

        defer {
            isProcessing = false
            activeExecutionTask = nil
        }

        do {
            let executionTask = Task { @MainActor [weak self] in
                guard let self else { throw CancellationError() }
                if usesLargeWindowDuringProcessing {
                    self.floatingPanel.updateLiveResult(statusText: tr("正在请求 \(placeholderService.displayName)…"))
                } else {
                    self.floatingPanel.showProgress(text: tr("正在请求 \(placeholderService.displayName)…"))
                }

                let result = try await workflowService.execute(selection: selection)
                guard !self.currentProcessingCancellationRequested else { throw CancellationError() }

                if usesLargeWindowDuringProcessing {
                    self.floatingPanel.updateLiveResult(statusText: tr("\(placeholderService.displayName) 已完成"))
                } else {
                    self.floatingPanel.showProgress(text: tr("\(placeholderService.displayName) 已完成"))
                }

                return AIServiceExecutionBundle(primary: result)
            }
            activeExecutionTask = executionTask
            let executionBundle = try await executionTask.value
            guard !currentProcessingCancellationRequested else { return }
            let executionResult = executionBundle.primary

            let outcome = await deliver(executionResult.applyText, mode: resultHandlingMode,
                                        selection: selection, clipboardVersion: clipboardVersion)
            guard !currentProcessingCancellationRequested else { return }

            lastStatusMessage = statusMessage(for: resultHandlingMode, outcome: outcome)
            recorder?.add(
                .init(
                    id: UUID(),
                    createdAt: Date(),
                    applicationName: selection.application.displayName,
                    bundleIdentifier: selection.application.bundleIdentifier,
                    agentName: workflow.resolvedName,
                    serviceName: executionResult.service.displayName,
                    sourceText: selection.rawText,
                    outputText: executionResult.applyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? executionResult.displayText : executionResult.applyText,
                    detectedLanguage: selection.processed.detectedLanguage,
                    autoApplied: outcome == .confirmed && resultHandlingMode != .copyResult,
                    notes: [
                        tr("执行路径：工作流"),
                        tr("完成动作：\(resultHandlingMode.displayName)"),
                        resultHandlingMode != .showFloatingPanel && outcome != .confirmed ? lastStatusMessage : nil,
                        selection.autoSelectedMode.map { tr("已自动选中\($0.displayName)") },
                        selection.processed.wasNormalized ? tr("已执行驼峰/下划线拆分") : nil,
                    ]
                    .compactMap { $0 }
                    .joined(separator: " · ")
                )
            )

            if outcome != .confirmed {
                floatingPanel.showResult(
                    model: workflowResultPanelModel(
                        workflow: workflow,
                        executionResult: executionResult,
                        handlingMode: resultHandlingMode,
                        writeBack: resultHandlingMode == .showFloatingPanel || resultHandlingMode == .copyResult ? nil : outcome,
                        selection: selection
                    ),
                    anchorRect: selection.preferredResultWindowAnchorBounds
                )
            } else {
                floatingPanel.hideResult()
                floatingPanel.hideProgress()
                floatingPanel.showHint(text: lastStatusMessage)
            }
        } catch is CancellationError {
            finishCancellation()
        } catch {
            guard !currentProcessingCancellationRequested else { return }
            lastStatusMessage = error.localizedDescription
            floatingPanel.showResult(
                model: .init(
                    title: workflow.resolvedName,
                    subtitle: selection.application.displayName,
                    text: error.localizedDescription,
                    statusText: tr("工作流执行失败"),
                    statusSymbol: "exclamationmark.triangle.fill",
                    primaryActionTitle: tr("关闭"),
                    onPrimaryAction: { [weak self] _ in
                        self?.floatingPanel.hideResult()
                    },
                    secondaryActionTitle: nil,
                    onSecondaryAction: nil,
                    onClose: { [weak self] in
                        self?.floatingPanel.hideResult()
                    },
                    serviceGroups: []
                ),
                anchorRect: selection.preferredResultWindowAnchorBounds
            )
        }
    }

    private func switchResultPanelAgent(
        to agentID: UUID,
        selection: SelectionSnapshot,
        recorder: HistoryStore.Recorder?,
        handlingMode: AIResultHandlingMode
    ) async {
        guard !isSelectionProcessingInFlight else { return }
        isSelectionProcessingInFlight = true
        defer { isSelectionProcessingInFlight = false }

        guard let agent = agentManager.agents.first(where: { $0.id == agentID }) else {
            floatingPanel.showHint(text: tr("原 Agent 已删除，请重新选择 Agent"))
            return
        }
        guard let configuration = panelConfiguration(for: agent, mode: handlingMode, in: selection.application) else { return }
        await executeAgent(selection: selection, configuration: configuration, recorder: recorder,
                           preserveCurrentWindowPosition: true)
    }

    // These are in-window jumps. They don't reactivate the app or present a second window.
    func showSettingsAgent(_ id: UUID, provider: UUID? = nil, section: AgentSettingsSection = .bindings) {
        selectedAgentSettingsID = id
        selectedAgentProviderID = provider
        agentSettingsSection = section
        selectedSettingsTab = .agents
    }

    func showSettingsProvider(_ id: UUID) {
        selectedProviderSettingsID = id
        selectedSettingsTab = .services
    }

    func openSettings(_ tab: SettingsTab, prepare: () -> Void = {}) {
        SettingsWindowController.shared.show {
            if tab == .general { generalSection = .permissions }
            prepare()
            selectedSettingsTab = tab
        }
    }

    func openWorkflowSettings(focusing workflowID: UUID? = nil) {
        openSettings(.workflows) { selectedWorkflowSettingsID = workflowID }
    }

    func openApplicationSettings(for application: KnownApplicationPreset) {
        openSettings(.applications) {
            showingApplicationPreview = true
            ManagedApplicationsStore.shared.add(application)
            selectedApplicationSettingsBundleIdentifier = application.bundleIdentifier
        }
    }

    func processSelectionFromStatusMenu(
        in target: FrontmostApplicationInfo?, trigger: ExecutionTriggerTarget?, recorder: HistoryStore.Recorder?,
        fromKeyboard: Bool = false
    ) async {
        StatusBarController.shared.closePopover()
        guard let target else {
            floatingPanel.showHint(text: tr("请先在其他应用中选中文本"))
            return
        }
        await processSelection(in: target, triggerTarget: trigger, recorder: recorder, fromShortcut: fromKeyboard)
    }

    func applyAppearancePreference() {
        let rawValue = UserDefaultsStore.shared.string(for: PreferenceKeys.appearancePreference, default: AppearancePreference.system.rawValue)
        switch AppearancePreference(rawValue: rawValue) ?? .system {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    private func providerConfiguration(
        for agent: AIAgent, mode: AIResultHandlingMode
    ) throws(SelectionPlan.Failure) -> ProviderQuery.Configuration {
        if let issue = serviceRegistry.blockingIssue {
            throw .init(issue.localizedDescription, settings: .services)
        }
        let services = serviceRegistry.enabledServices
        guard !services.isEmpty else {
            throw .init(tr("请先在设置中启用至少一个 AI 服务"), settings: .services)
        }
        let defaults = UserDefaultsStore.shared
        return .init(
            agent: agent, services: services, mode: mode,
            compare: defaults.bool(for: PreferenceKeys.useParallelServiceRace, default: false),
            maximumConcurrent: defaults.integer(for: PreferenceKeys.parallelServiceMaxConcurrency, default: 2)
        )
    }

    private func panelConfiguration(
        for agent: AIAgent, mode: AIResultHandlingMode, in application: FrontmostApplicationInfo
    ) -> ProviderQuery.Configuration? {
        do {
            let configuration = try providerConfiguration(for: agent, mode: mode)
            try SelectionPlan.Action.agent(configuration).validate()
            return configuration
        } catch {
            showSelectionFailure(error, in: application)
            return nil
        }
    }

    private func processingStatusText(for query: ProviderQuery) -> String {
        let count = query.services.count
        let status = if query.compares {
            query.limit < count ? tr("并发查询 \(query.limit)/\(count) 个供应商，其余排队中") : tr("并发查询 \(count) 个供应商")
        } else {
            tr("准备处理选中文本")
        }
        if query.duplicateCount == 1 { return tr("\(status) · 已合并 1 个重复配置") }
        return query.duplicateCount > 0 ? tr("\(status) · 已合并 \(query.duplicateCount) 个重复配置") : status + "…"
    }

    private func runQuery(_ query: ProviderQuery, text: String, inWindow: Bool) async throws -> AIServiceExecutionBundle {
        if query.compares && inWindow {
            for (index, service) in query.services.enumerated() {
                floatingPanel.upsertLiveServiceGroup(
                    id: service.id, serviceName: service.displayName, providerName: service.providerKind.rawValue,
                    contentText: "", isQueued: index >= query.limit, order: index, isStreaming: true
                )
            }
        }
        let task = Task { @MainActor [weak self] in
            try await query.run(text, onUpdate: { [weak self] index, progress in
                guard let self, !self.currentProcessingCancellationRequested, !Task.isCancelled else { return }
                self.showQueryProgress(progress, at: index, for: query, inWindow: inWindow)
            })
        }
        activeExecutionTask = task
        return try await task.value
    }

    private func showQueryProgress(_ progress: ProviderQuery.Progress, at index: Int, for query: ProviderQuery, inWindow: Bool) {
        let service = query.services[index]
        let name = service.displayName
        var status: String?
        var content = ""
        var isPrimary = false
        var isError = false
        var isStreaming = true
        switch progress {
        case .started:
            // The initial comparison rows were already inserted in priority order.
            if query.compares && index < query.limit { return }
            if !query.compares { status = tr("正在请求 \(name)…") }
        case .preview(let partial):
            content = partial
            if !query.compares { status = inWindow ? tr("\(name) 正在返回…") : "\(name) · \(partial.suffix(40))" }
        case .finished(let row, let count):
            content = row.text ?? row.errorMessage ?? tr("服务未返回结果")
            isPrimary = row.isPrimary
            isError = !row.isSuccess
            isStreaming = false
            if query.compares {
                status = tr("已返回 \(count)/\(query.services.count) · \(name)")
            } else if row.isSuccess {
                status = tr("\(name) 已完成")
            } else {
                status = count < query.services.count ? tr("\(name) 失败，尝试下一个服务…") : tr("\(name) 请求失败")
            }
        }
        if inWindow {
            if let status { floatingPanel.updateLiveResult(statusText: status) }
            floatingPanel.upsertLiveServiceGroup(
                id: service.id, serviceName: name, providerName: service.providerKind.rawValue,
                contentText: content, order: index, isPrimary: isPrimary, isError: isError, isStreaming: isStreaming
            )
        } else if let status {
            floatingPanel.showProgress(text: status)
        }
    }

    private func deliver(_ text: String, mode: AIResultHandlingMode, selection: SelectionSnapshot,
                         clipboardVersion: Int?) async -> WriteBackOutcome {
        guard !selection.isManualInput, !currentProcessingCancellationRequested else { return .notSent }
        if mode == .copyResult {
            return PasteboardManager.shared.copyResult(text, ifUnchanged: clipboardVersion)
        }
        return await replacementService.applyResult(text, mode: mode, snapshot: selection)
    }

    private func statusMessage(for mode: AIResultHandlingMode, outcome: WriteBackOutcome) -> String {
        if mode == .copyResult, outcome != .confirmed { return tr("未自动复制，请在浮窗中手动复制") }
        if mode != .showFloatingPanel, outcome == .notSent { return outcome.message }
        guard outcome == .confirmed else {
            switch mode {
            case .copyResult:
                return tr("未自动复制，请在浮窗中手动复制")
            case .replaceSelection:
                return tr("未确认写回，请检查原文后再操作")
            case .appendAfterSelection:
                return tr("未确认增添，请检查原文后再操作")
            case .showFloatingPanel:
                return tr("处理完成，结果已显示在浮窗中")
            }
        }

        switch mode {
        case .copyResult:
            return tr("已复制到剪贴板")
        case .replaceSelection:
            return tr("处理完成并自动回填原文")
        case .appendAfterSelection:
            return tr("处理完成并自动增添到原文后")
        case .showFloatingPanel:
            return tr("处理完成，结果已显示在浮窗中")
        }
    }

    private func loadingActionTitles(for mode: AIResultHandlingMode) -> (primary: String, secondary: String?) {
        switch mode {
        case .replaceSelection:
            return (tr("回填替换"), tr("增添"))
        case .appendAfterSelection:
            return (tr("增添到原文后"), tr("回填替换"))
        case .showFloatingPanel, .copyResult:
            return (tr("回填替换"), tr("增添"))
        }
    }

    private func loadingHeaderMetadata(
        for services: [AIServiceConfig],
        useParallelQuery: Bool
    ) -> (serviceName: String, providerName: String?) {
        guard let firstService = services.first else {
            return (tr("未选择服务"), nil)
        }

        if useParallelQuery {
            return (tr("并发查询"), tr("\(services.count) 个供应商"))
        }

        return (firstService.displayName, firstService.providerKind.rawValue)
    }

    private func applicationPreset(for application: FrontmostApplicationInfo) -> KnownApplicationPreset {
        .init(
            displayName: application.displayName,
            bundleIdentifier: application.bundleIdentifier,
            appPath: application.runningApplication?.bundleURL?.path
        )
    }

    private func resultPanelModel(
        agent: AIAgent,
        executionBundle: AIServiceExecutionBundle,
        handlingMode: AIResultHandlingMode,
        writeBack: WriteBackOutcome?,
        selection: SelectionSnapshot
    ) -> ResultPanelModel {
        let resultText = executionBundle.primary.displayText
        let serviceName = executionBundle.primary.service.displayName
        let agentOptions = ResultPanelAgentOption.options(for: agentManager.agents)
        let actions = loadingActionTitles(for: handlingMode)

        return .init(
            title: agent.name,
            subtitle: serviceName,
            providerName: executionBundle.primary.service.providerKind.rawValue,
            agentOptions: agentOptions,
            selectedAgentID: agent.id,
            text: resultText,
            actionText: executionBundle.primary.applyText,
            statusText: handlingMode == .copyResult ? tr("未自动复制，请在浮窗中手动复制") : tr("仅浮窗显示"),
            statusSymbol: "sparkles",
            writeBackOutcome: writeBack,
            onAgentSelected: { [weak self] selectedAgentID in
                guard selectedAgentID != agent.id else { return }
                let recorder = selection.isManualInput ? nil : self?.historyStore.recorder
                self?.floatingPanel.enqueueRequest {
                    await self?.switchResultPanelAgent(
                        to: selectedAgentID,
                        selection: selection,
                        recorder: recorder,
                        handlingMode: .showFloatingPanel
                    )
                }
            },
            inlinePromptPlaceholder: tr("继续调整\(agent.name)…"),
            onInlinePromptSubmit: { [weak self] instruction, currentDisplayedText in
                let recorder = selection.isManualInput ? nil : self?.historyStore.recorder
                self?.floatingPanel.enqueueRequest {
                    await self?.reviseResultInFloatingPanel(
                        instruction: instruction,
                        selection: selection,
                        recorder: recorder,
                        agent: agent,
                        currentResultText: currentDisplayedText,
                        handlingMode: handlingMode
                    )
                }
            },
            primaryWriteMode: selection.isManualInput ? nil : handlingMode.manualActions.primary, dockAction: agent.dockAction,
            primaryActionTitle: actions.primary,
            onPrimaryAction: writeAction(handlingMode.manualActions.primary, selection: selection),
            secondaryActionTitle: actions.secondary,
            onSecondaryAction: writeAction(handlingMode.manualActions.secondary, selection: selection),
            onClose: { [weak self] in
                self?.floatingPanel.hideResult()
            },
            serviceGroups: executionBundle.parallelResults.map {
                .init(
                    id: $0.service.id,
                    serviceName: $0.service.displayName,
                    providerName: $0.service.providerKind.rawValue,
                    contentText: $0.text ?? ($0.errorMessage ?? tr("服务未返回结果")),
                    isPrimary: $0.isPrimary,
                    isError: !$0.isSuccess,
                    isStreaming: false
                )
            }
        )
    }

    private func workflowResultPanelModel(
        workflow: CustomWorkflow,
        executionResult: AIServiceExecutionResult,
        handlingMode: AIResultHandlingMode,
        writeBack: WriteBackOutcome?,
        selection: SelectionSnapshot
    ) -> ResultPanelModel {
        let actions = loadingActionTitles(for: handlingMode)

        return .init(
            title: workflow.resolvedName,
            subtitle: executionResult.service.displayName,
            providerName: tr("工作流调用"),
            text: executionResult.displayText,
            actionText: executionResult.applyText,
            statusText: handlingMode == .copyResult ? tr("未自动复制，请在浮窗中手动复制") : tr("仅浮窗显示"),
            statusSymbol: "sparkles",
            writeBackOutcome: writeBack,
            primaryWriteMode: selection.isManualInput ? nil : handlingMode.manualActions.primary,
            primaryActionTitle: actions.primary,
            onPrimaryAction: writeAction(handlingMode.manualActions.primary, selection: selection),
            secondaryActionTitle: actions.secondary,
            onSecondaryAction: writeAction(handlingMode.manualActions.secondary, selection: selection),
            onClose: { [weak self] in
                self?.floatingPanel.hideResult()
            },
            serviceGroups: []
        )
    }

    private func reviseResultInFloatingPanel(
        instruction: String,
        selection: SelectionSnapshot,
        recorder: HistoryStore.Recorder?,
        agent previousAgent: AIAgent,
        currentResultText: String,
        handlingMode: AIResultHandlingMode
    ) async {
        guard !isSelectionProcessingInFlight else { return }
        isSelectionProcessingInFlight = true
        defer { isSelectionProcessingInFlight = false }
        let trimmedInstruction = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedInstruction.isEmpty else { return }

        guard let agent = agentManager.agents.first(where: { $0.id == previousAgent.id }) else {
            floatingPanel.showHint(text: tr("原 Agent 已删除，请重新选择 Agent"))
            return
        }
        guard let configuration = panelConfiguration(for: agent, mode: handlingMode, in: selection.application) else { return }
        let query = ProviderQuery(configuration)
        let revisionInput = revisedPromptInput(
            originalText: selection.processed.text,
            currentResultText: currentResultText,
            instruction: trimmedInstruction
        )

        isProcessing = true
        currentProcessingCancellationRequested = false
        defer {
            isProcessing = false
            activeExecutionTask = nil
        }

        let loadingActions = loadingActionTitles(for: handlingMode)
        let loadingHeader = loadingHeaderMetadata(for: query.services, useParallelQuery: query.compares)
        floatingPanel.beginLiveResult(
            title: agent.name,
            subtitle: loadingHeader.serviceName,
            providerName: loadingHeader.providerName,
            summaryText: trimmedInstruction,
            statusText: tr("根据你的补充说明重新生成…"),
            primaryWriteMode: selection.isManualInput ? nil : handlingMode.manualActions.primary, dockAction: agent.dockAction,
            primaryActionTitle: loadingActions.primary,
            secondaryActionTitle: loadingActions.secondary,
            onPrimaryAction: writeAction(handlingMode.manualActions.primary, selection: selection),
            onSecondaryAction: writeAction(handlingMode.manualActions.secondary, selection: selection),
            anchorRect: selection.preferredResultWindowAnchorBounds,
            preserveCurrentWindowPosition: true
        )

        do {
            let executionBundle = try await runQuery(query, text: revisionInput, inWindow: true)
            guard !currentProcessingCancellationRequested else { return }

            lastStatusMessage = tr("已根据补充说明更新浮窗结果")
            recorder?.add(
                .init(
                    id: UUID(),
                    createdAt: Date(),
                    applicationName: selection.application.displayName,
                    bundleIdentifier: selection.application.bundleIdentifier,
                    agentName: agent.name,
                    serviceName: executionBundle.primary.service.displayName,
                    sourceText: selection.rawText,
                    outputText: executionBundle.primary.applyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? executionBundle.primary.displayText : executionBundle.primary.applyText,
                    detectedLanguage: selection.processed.detectedLanguage,
                    autoApplied: false,
                    notes: tr("浮窗修订")
                )
            )
            floatingPanel.showResult(
                model: resultPanelModel(
                    agent: agent,
                    executionBundle: executionBundle,
                    handlingMode: handlingMode,
                    writeBack: nil,
                    selection: selection
                ),
                anchorRect: selection.preferredResultWindowAnchorBounds,
                preserveCurrentWindowPosition: true
            )
        } catch is CancellationError {
            finishCancellation()
        } catch {
            guard !currentProcessingCancellationRequested else { return }
            lastStatusMessage = error.localizedDescription
            floatingPanel.showResult(
                model: .init(
                    title: tr("\(agent.name) · 修订失败"),
                    subtitle: selection.application.displayName,
                    text: error.localizedDescription,
                    statusText: tr("请求失败"),
                    statusSymbol: "exclamationmark.triangle.fill",
                    inlinePromptPlaceholder: tr("基于上次结果重试，请输入新要求…"),
                    onInlinePromptSubmit: { [weak self] newInstruction, _ in
                        let recorder = selection.isManualInput ? nil : self?.historyStore.recorder
                        self?.floatingPanel.enqueueRequest {
                            await self?.reviseResultInFloatingPanel(
                                instruction: newInstruction,
                                selection: selection,
                                recorder: recorder,
                                agent: agent,
                                currentResultText: currentResultText,
                                handlingMode: handlingMode
                            )
                        }
                    },
                    primaryActionTitle: tr("关闭"),
                    onPrimaryAction: { [weak self] _ in
                        self?.floatingPanel.hideResult()
                    },
                    secondaryActionTitle: nil,
                    onSecondaryAction: nil,
                    onClose: { [weak self] in
                        self?.floatingPanel.hideResult()
                    },
                    serviceGroups: []
                ),
                anchorRect: selection.preferredResultWindowAnchorBounds,
                preserveCurrentWindowPosition: true
            )
        }
    }

    private func revisedPromptInput(originalText: String, currentResultText: String, instruction: String) -> String {
        tr("""
        原始文本：
        \(originalText)

        当前生成结果：
        \(currentResultText)

        用户补充要求：
        \(instruction)

        请严格根据“用户补充要求”修改“当前生成结果”，必要时回看“原始文本”校正事实与表达。只输出修改后的最终结果，不要附加解释。
        """)
    }
}
