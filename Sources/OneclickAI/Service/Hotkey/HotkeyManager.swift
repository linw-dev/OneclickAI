import AppKit
import Combine
import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let oneclickAITrigger = Self("oneclickAITrigger")
    static let oneclickAIActionPalette = Self("oneclickAIActionPalette", default: ActionPaletteShortcutBinding.suggested)
    static let oneclickAIFocusResult = Self("oneclickAIFocusResult", default: .init(.j, modifiers: [.control, .shift]))

    static func oneclickAIAppTrigger(bundleIdentifier: String) -> Self {
        Self("oneclickAITrigger.\(bundleIdentifier)")
    }

    static func oneclickAIAgentTrigger(shortcutID: UUID) -> Self {
        Self("oneclickAITrigger.agent.\(shortcutID.uuidString)")
    }

    static func oneclickAIWorkflowTrigger(shortcutID: UUID) -> Self {
        Self("oneclickAITrigger.workflow.\(shortcutID.uuidString)")
    }
}

@MainActor
final class HotkeyManager: ObservableObject {
    static let shared = HotkeyManager()

    @Published private(set) var isFnEventTapEnabled = false
    @Published private(set) var lastRegistrationMessage = tr("快捷键未初始化")
    @Published private(set) var shortcutConflictMessages: [UUID: String] = [:]
    @Published private(set) var configuredShortcuts = ShortcutSetup()
    @Published private(set) var resultFocusBinding = ResultFocusBinding()
    @Published private(set) var paletteBinding = ActionPaletteShortcutBinding()

    // A newly added keyboard rule is only a placeholder until a key is recorded.
    struct ShortcutSetup: Equatable {
        private(set) var hasAgent = false
        private(set) var hasWorkflow = false
        var hasAny: Bool { hasAgent || hasWorkflow }

        mutating func include(_ target: ExecutionTriggerTarget, mode: ShortcutMode, recorded: Bool) {
            guard mode == .fnKey || recorded else { return }
            switch target {
            case .agent: hasAgent = true
            case .workflow: hasWorkflow = true
            }
        }
    }

    @Published var disabledGlobalAgentAssignments: [AppDisabledGlobalAgentAssignment] {
        didSet {
            let sanitized = sanitizedDisabledGlobalAgentAssignments(from: disabledGlobalAgentAssignments)
            guard sanitized == disabledGlobalAgentAssignments else {
                disabledGlobalAgentAssignments = sanitized
                return
            }
            UserDefaultsStore.shared.saveCodable(disabledGlobalAgentAssignments, forKey: PreferenceKeys.disabledGlobalAgentAssignments)
            refreshShortcutState()
        }
    }

    @Published var preferredAppAgentAssignments: [AppPreferredAgentAssignment] {
        didSet {
            let sanitized = sanitizedPreferredAppAgentAssignments(from: preferredAppAgentAssignments)
            guard sanitized == preferredAppAgentAssignments else {
                preferredAppAgentAssignments = sanitized
                return
            }
            UserDefaultsStore.shared.saveCodable(preferredAppAgentAssignments, forKey: PreferenceKeys.preferredAppAgentAssignments)
        }
    }

    @Published var assignments: [AppShortcutAssignment] {
        didSet {
            UserDefaultsStore.shared.saveCodable(assignments, forKey: PreferenceKeys.appShortcutAssignments)
            refreshRegistration()
        }
    }

    @Published var agentShortcutAssignments: [AgentShortcutAssignment] {
        didSet {
            let sanitized = sanitizedAgentShortcutAssignments(from: agentShortcutAssignments)
            guard sanitized == agentShortcutAssignments else {
                resetRemovedShortcuts(from: agentShortcutAssignments, keeping: sanitized)
                agentShortcutAssignments = sanitized
                return
            }

            UserDefaultsStore.shared.saveCodable(agentShortcutAssignments, forKey: PreferenceKeys.agentShortcutAssignments)

            let sanitizedDisabledAssignments = sanitizedDisabledGlobalAgentAssignments(from: disabledGlobalAgentAssignments)
            if sanitizedDisabledAssignments != disabledGlobalAgentAssignments {
                disabledGlobalAgentAssignments = sanitizedDisabledAssignments
            }

            let sanitizedPreferredAssignments = sanitizedPreferredAppAgentAssignments(from: preferredAppAgentAssignments)
            if sanitizedPreferredAssignments != preferredAppAgentAssignments {
                preferredAppAgentAssignments = sanitizedPreferredAssignments
            }

            refreshShortcutState()
            syncAgentKeyboardShortcutHandlers()
            refreshRegistration()
        }
    }

    @Published var disabledGlobalWorkflowAssignments: [AppDisabledGlobalWorkflowAssignment] {
        didSet {
            let sanitized = sanitizedDisabledGlobalWorkflowAssignments(from: disabledGlobalWorkflowAssignments)
            guard sanitized == disabledGlobalWorkflowAssignments else {
                disabledGlobalWorkflowAssignments = sanitized
                return
            }
            UserDefaultsStore.shared.saveCodable(disabledGlobalWorkflowAssignments, forKey: PreferenceKeys.disabledGlobalWorkflowAssignments)
            refreshShortcutState()
        }
    }

    @Published var workflowShortcutAssignments: [WorkflowShortcutAssignment] {
        didSet {
            let sanitized = sanitizedWorkflowShortcutAssignments(from: workflowShortcutAssignments)
            guard sanitized == workflowShortcutAssignments else {
                resetRemovedWorkflowShortcuts(from: workflowShortcutAssignments, keeping: sanitized)
                workflowShortcutAssignments = sanitized
                return
            }

            UserDefaultsStore.shared.saveCodable(workflowShortcutAssignments, forKey: PreferenceKeys.workflowShortcutAssignments)

            let sanitizedDisabledAssignments = sanitizedDisabledGlobalWorkflowAssignments(from: disabledGlobalWorkflowAssignments)
            if sanitizedDisabledAssignments != disabledGlobalWorkflowAssignments {
                disabledGlobalWorkflowAssignments = sanitizedDisabledAssignments
            }

            refreshShortcutState()
            syncWorkflowKeyboardShortcutHandlers()
            refreshRegistration()
        }
    }

    var onTrigger: ((ExecutionTriggerTarget, FrontmostApplicationInfo) -> Void)?
    var onOpenPalette: (() -> Void)? {
        didSet {
            syncPaletteRegistration()
            syncLocalPaletteMonitor()
        }
    }
    private var localPaletteMonitor: Any?
    private var resultFocusHandler: (() -> Void)?
    private var palettePress = ActionPaletteKeyPress()
    private var paletteIsPresented = false

    /// Carbon can deliver a key from the nonactivating panel to the original
    /// editor's action. Leave the palette toggle alone, suspend direct triggers.
    func setPalettePresented(_ presented: Bool) {
        guard paletteIsPresented != presented else { return }
        paletteIsPresented = presented
        pendingFnTarget = nil
        if presented {
            KeyboardShortcuts.disable(triggerNames + [.oneclickAIFocusResult])
        } else {
            refreshResultFocusShortcut()
        }
    }
    private var systemUsesPaletteDefault = ActionPaletteShortcutBinding.systemUsesSuggestedShortcut()
    private var voiceOverObservation: AnyCancellable?

    private var fnMonitor: FnKeyEventTap?
    private var registeredAgentShortcutIDs = Set<UUID>()
    private var registeredWorkflowShortcutIDs = Set<UUID>()
    private var suppressedRecorderResetAssignmentIDs = Set<UUID>()
    private var pendingFnTarget: (target: ExecutionTriggerTarget, application: FrontmostApplicationInfo)?

    private init() {
        let store = UserDefaultsStore.shared
        let legacyAssignments = store.loadCodable(
            [AppShortcutAssignment].self,
            forKey: PreferenceKeys.appShortcutAssignments,
            default: []
        )

        assignments = []
        agentShortcutAssignments = store.loadCodable(
            [AgentShortcutAssignment].self,
            forKey: PreferenceKeys.agentShortcutAssignments,
            default: []
        )
        disabledGlobalAgentAssignments = store.loadCodable(
            [AppDisabledGlobalAgentAssignment].self,
            forKey: PreferenceKeys.disabledGlobalAgentAssignments,
            default: []
        )
        preferredAppAgentAssignments = store.loadCodable(
            [AppPreferredAgentAssignment].self,
            forKey: PreferenceKeys.preferredAppAgentAssignments,
            default: []
        )
        workflowShortcutAssignments = store.loadCodable(
            [WorkflowShortcutAssignment].self,
            forKey: PreferenceKeys.workflowShortcutAssignments,
            default: []
        )
        disabledGlobalWorkflowAssignments = store.loadCodable(
            [AppDisabledGlobalWorkflowAssignment].self,
            forKey: PreferenceKeys.disabledGlobalWorkflowAssignments,
            default: []
        )

        agentShortcutAssignments = sanitizedAgentShortcutAssignments(from: agentShortcutAssignments)
        workflowShortcutAssignments = sanitizedWorkflowShortcutAssignments(from: workflowShortcutAssignments)
        disabledGlobalAgentAssignments = sanitizedDisabledGlobalAgentAssignments(from: disabledGlobalAgentAssignments)
        disabledGlobalWorkflowAssignments = sanitizedDisabledGlobalWorkflowAssignments(from: disabledGlobalWorkflowAssignments)
        preferredAppAgentAssignments = sanitizedPreferredAppAgentAssignments(from: preferredAppAgentAssignments)

        resetLegacyPrimaryTriggers(from: legacyAssignments)
        sanitizeStoredKeyboardShortcuts()
        // Install once. Recording, permission changes and reloading shortcuts
        // adjust the registration only, never the number of handlers.
        KeyboardShortcuts.onKeyDown(for: .oneclickAIActionPalette) { [weak self] in
            guard let self, !self.isRecording else { return }
            self.palettePress.begin(self.paletteBinding)
        }
        KeyboardShortcuts.onKeyUp(for: .oneclickAIActionPalette) { [weak self] in
            guard let self, self.palettePress.finish(self.paletteBinding), !self.isRecording,
                  Self.allowsPalette(in: NSApp?.keyWindow) else { return }
            self.onOpenPalette?()
        }
        KeyboardShortcuts.onKeyUp(for: .oneclickAIFocusResult) { [weak self] in
            guard let self, !self.paletteIsPresented, self.resultFocusBinding.availableShortcut != nil else { return }
            self.resultFocusHandler?()
        }
        refreshShortcutState()
        syncAgentKeyboardShortcutHandlers()
        syncWorkflowKeyboardShortcutHandlers()
        // The bundled recorder pauses callbacks but Carbon still intercepts
        // assigned keys. Release them so the recorder can report conflicts.
        recorderObservation = NotificationCenter.default.publisher(
            for: Notification.Name("KeyboardShortcuts_recorderActiveStatusDidChange")
        )
        .compactMap { $0.userInfo?["isActive"] as? Bool }
        .removeDuplicates()
        .sink { [weak self] active in
            guard let self, self.recordingGlobal != active else { return }
            self.recordingGlobal = active
            self.syncRecorderRegistration()
        }
    }

    var currentMode: ShortcutMode {
        .keyboardShortcut
    }

    var requiresFnEventTap: Bool {
        resolvedRules.contains(where: { $0.mode == .fnKey })
    }

    var globalShortcutDescription: String {
        tr("按规则触发")
    }

    var currentShortcutDescription: String {
        globalShortcutDescription
    }

    func start() {
        if voiceOverObservation == nil {
            voiceOverObservation = NSWorkspace.shared.publisher(for: \.isVoiceOverEnabled, options: [.new])
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.refreshResultFocusShortcut() }
        }
        refreshRegistration()
    }

    var paletteShortcutLabel: String? { paletteBinding.availableShortcut?.description }

    private func paletteCandidate(_ shortcut: KeyboardShortcuts.Shortcut?,
                                  assigned: Set<KeyboardShortcuts.Shortcut>) -> ActionPaletteShortcutBinding {
        let voiceOver = NSWorkspace.shared.isVoiceOverEnabled &&
            shortcut?.modifiers.contains([.control, .option]) == true
        let reserved = voiceOver || (shortcut == ActionPaletteShortcutBinding.suggested && systemUsesPaletteDefault)
        return ActionPaletteShortcutBinding(
            shortcut, assigned: assigned, focus: KeyboardShortcuts.Name.oneclickAIFocusResult.shortcut,
            matchesResult: shortcut.map { ResultKeyBinding.matchesAny($0) } ?? false,
            systemReserved: reserved
        )
    }

    func updatePaletteShortcut(_ shortcut: KeyboardShortcuts.Shortcut?) -> String? {
        let name = KeyboardShortcuts.Name.oneclickAIActionPalette
        let candidate = paletteCandidate(shortcut, assigned: Set(triggerNames.compactMap { $0.shortcut }))
        // KeyboardShortcuts.Recorder already wrote the candidate. Roll back a conflict
        // before re-enabling any keys, including the previous user assignment.
        let accepted = candidate.conflict == nil ? shortcut : paletteBinding.shortcut
        if name.shortcut != accepted { name.shortcut = accepted }
        refreshResultFocusShortcut()
        return candidate.conflict?.message
    }

    private func syncPaletteRegistration() {
        guard !isRecording, !paletteBinding.sharesRegistration else { return }
        if onOpenPalette != nil, paletteBinding.availableShortcut != nil {
            KeyboardShortcuts.enable(.oneclickAIActionPalette)
        } else {
            KeyboardShortcuts.disable(.oneclickAIActionPalette)
        }
    }

    private static func allowsPalette(in window: NSWindow?) -> Bool {
        NSApp?.modalWindow == nil && window?.attachedSheet == nil && window?.sheetParent == nil &&
            (window?.firstResponder as? NSTextView)?.hasMarkedText() != true
    }

    // A key event delivered directly to our own window can bypass Carbon.
    // Only use a local fallback. Other apps still use the registered hotkey.
    static func matchesLocalPaletteKey(_ event: NSEvent, binding: ActionPaletteShortcutBinding) -> Bool {
        guard event.type == .keyDown, let shortcut = binding.availableShortcut,
              event.keyCode == shortcut.carbonKeyCode, KeyboardShortcuts.Shortcut(event: event) == shortcut,
              let window = event.window ?? NSApp?.keyWindow, window.isKeyWindow else { return false }
        return allowsPalette(in: window)
    }

    private func syncLocalPaletteMonitor() {
        if onOpenPalette == nil {
            if let localPaletteMonitor { NSEvent.removeMonitor(localPaletteMonitor) }
            localPaletteMonitor = nil
        } else if localPaletteMonitor == nil {
            localPaletteMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, !self.isRecording,
                      Self.matchesLocalPaletteKey(event, binding: self.paletteBinding) else { return event }
                // Consume a paired Carbon release if this event also began a global press.
                self.palettePress.cancel()
                if !event.isARepeat { self.onOpenPalette?() }
                return nil
            }
        }
    }

    var resultFocusShortcutDescription: String? {
        resultFocusBinding.availableShortcut?.description
    }

    private var localFocusMonitor: Any?

    func setResultFocusHandler(_ handler: (() -> Void)?) {
        resultFocusHandler = handler
        syncResultFocusRegistration()
        if handler == nil, let localFocusMonitor {
            NSEvent.removeMonitor(localFocusMonitor)
            self.localFocusMonitor = nil
        } else if handler != nil, localFocusMonitor == nil {
            // App-directed events can bypass Carbon. Handle the same shortcut
            // in our own windows, respecting sheets, recorders and marked text.
            localFocusMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, !self.paletteIsPresented, !self.isRecording, let window = event.window, window.isKeyWindow,
                      window.attachedSheet == nil, window.sheetParent == nil,
                      let shortcut = self.resultFocusBinding.availableShortcut,
                      KeyboardShortcuts.Shortcut(event: event) == shortcut,
                      (window.firstResponder as? NSTextView)?.hasMarkedText() != true else { return event }
                if !event.isARepeat { self.resultFocusHandler?() }
                return nil
            }
        }
    }

    private var triggerNames: [KeyboardShortcuts.Name] {
        resolvedRules.filter { $0.mode == .keyboardShortcut }.map { keyboardShortcutName(for: $0) }
    }

    var configuredGlobalKeys: Set<KeyboardShortcuts.Shortcut> {
        var keys = Set((triggerNames + [.oneclickAIFocusResult]).compactMap { $0.shortcut })
        if let shortcut = paletteBinding.availableShortcut { keys.insert(shortcut) }
        return keys
    }

    func conflictsWithGlobalShortcut(_ shortcut: KeyboardShortcuts.Shortcut) -> Bool {
        configuredGlobalKeys.contains(shortcut)
    }

    private func focusBinding(for shortcut: KeyboardShortcuts.Shortcut?,
                              assigned: Set<KeyboardShortcuts.Shortcut>) -> ResultFocusBinding {
        ResultFocusBinding(
            shortcut, assigned: assigned,
            matchesAction: shortcut.map { ResultKeyBinding.matchesAny($0) } ?? false
        )
    }

    func updateResultFocusShortcut(_ shortcut: KeyboardShortcuts.Shortcut?) -> String? {
        let name = KeyboardShortcuts.Name.oneclickAIFocusResult
        let candidate = focusBinding(for: shortcut, assigned: Set(triggerNames.compactMap { $0.shortcut }))
        let conflict = shortcut != nil && shortcut == paletteBinding.availableShortcut
            ? tr("这个快捷键已用于打开动作面板，请改用其他组合键。")
            : candidate.conflict?.message
        // Recorder saves before notifying us. Restore the previous binding on conflict.
        let accepted = conflict == nil ? shortcut : resultFocusBinding.shortcut
        if name.shortcut != accepted { name.shortcut = accepted }
        refreshResultFocusShortcut()
        return conflict
    }

    private var recorderObservation: AnyCancellable?
    private var recordingGlobal = false
    private var recordingResultAction = false
    private var isRecording: Bool { recordingGlobal || recordingResultAction }

    func setRecordingResultAction(_ recording: Bool) {
        recordingResultAction = recording
        syncRecorderRegistration()
    }

    private func syncRecorderRegistration() {
        if isRecording {
            palettePress.cancel()
            KeyboardShortcuts.disable(triggerNames + [.oneclickAIFocusResult, .oneclickAIActionPalette])
        } else {
            refreshResultFocusShortcut()
        }
    }

    func syncResultFocusRegistration() {
        guard !isRecording, !paletteIsPresented else { return }
        let visible = resultFocusHandler != nil && NSApp?.isHidden != true
        if resultFocusBinding.needsRegistration(panelVisible: visible) {
            KeyboardShortcuts.enable(.oneclickAIFocusResult)
        } else {
            KeyboardShortcuts.disable(.oneclickAIFocusResult)
        }
    }

    private func resetTriggerShortcuts(_ names: [KeyboardShortcuts.Name]) {
        KeyboardShortcuts.reset(names)
        refreshResultFocusShortcut()
    }

    func refreshResultFocusShortcut() {
        // Recording or clearing a shared key unregisters the combination for
        // every name. Re-enable affected triggers even after rejected recordings.
        let triggers = triggerNames
        if !isRecording && !paletteIsPresented { KeyboardShortcuts.enable(triggers) }
        let assigned = Set(triggers.compactMap { $0.shortcut })
        let binding = focusBinding(for: KeyboardShortcuts.Name.oneclickAIFocusResult.shortcut, assigned: assigned)
        if resultFocusBinding != binding { resultFocusBinding = binding }
        syncResultFocusRegistration()
        let palette = paletteCandidate(KeyboardShortcuts.Name.oneclickAIActionPalette.shortcut, assigned: assigned)
        if paletteBinding != palette {
            palettePress.cancel()
            paletteBinding = palette
        }
        syncPaletteRegistration()
    }

    func refreshRegistration() {
        let reserved = ActionPaletteShortcutBinding.systemUsesSuggestedShortcut()
        if reserved != systemUsesPaletteDefault {
            systemUsesPaletteDefault = reserved
            refreshResultFocusShortcut()
        }
        guard requiresFnEventTap else {
            _ = enableFnMonitor(false)
            isFnEventTapEnabled = false
            pendingFnTarget = nil
            lastRegistrationMessage = tr("当前只使用组合键快捷键")
            return
        }

        let started = enableFnMonitor(true)
        isFnEventTapEnabled = started
        lastRegistrationMessage = started
            ? tr("Fn 快捷键监听已启用")
            : tr("Fn 快捷键监听启用失败，请授予辅助功能权限；部分系统还需要输入监控权限")
    }

    func option(for preset: KnownApplicationPreset) -> AppShortcutOption {
        .followGlobal
    }

    func setOption(_ option: AppShortcutOption, for preset: KnownApplicationPreset) {
        removeAssignment(for: preset, clearShortcut: true)
    }

    func removeAssignment(for preset: KnownApplicationPreset, clearShortcut: Bool = false) {
        assignments.removeAll { $0.bundleIdentifier == preset.bundleIdentifier }
        if clearShortcut || KeyboardShortcuts.getShortcut(for: keyboardShortcutName(for: preset)) != nil {
            KeyboardShortcuts.reset(keyboardShortcutName(for: preset))
        }
    }

    var globalAgentShortcuts: [AgentShortcutAssignment] {
        agentShortcutAssignments.filter(\.isGlobal)
    }

    func globalAgentShortcut(for agentID: UUID) -> AgentShortcutAssignment? {
        globalAgentShortcuts.first(where: { $0.agentID == agentID })
    }

    func agentShortcuts(for preset: KnownApplicationPreset) -> [AgentShortcutAssignment] {
        agentShortcuts(forBundleIdentifier: preset.bundleIdentifier)
    }

    func agentShortcuts(forBundleIdentifier bundleIdentifier: String) -> [AgentShortcutAssignment] {
        agentShortcutAssignments.filter { $0.bundleIdentifier == bundleIdentifier }
    }

    var globalWorkflowShortcuts: [WorkflowShortcutAssignment] {
        workflowShortcutAssignments.filter(\.isGlobal)
    }

    func globalWorkflowShortcut(for workflowID: UUID) -> WorkflowShortcutAssignment? {
        globalWorkflowShortcuts.first(where: { $0.workflowID == workflowID })
    }

    func workflowShortcuts(for preset: KnownApplicationPreset) -> [WorkflowShortcutAssignment] {
        workflowShortcuts(forBundleIdentifier: preset.bundleIdentifier)
    }

    func workflowShortcuts(forBundleIdentifier bundleIdentifier: String) -> [WorkflowShortcutAssignment] {
        workflowShortcutAssignments.filter { $0.bundleIdentifier == bundleIdentifier }
    }

    func preferredAgentID(for preset: KnownApplicationPreset) -> UUID? {
        preferredAgentID(forBundleIdentifier: preset.bundleIdentifier)
    }

    func preferredAgentID(forBundleIdentifier bundleIdentifier: String?) -> UUID? {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else { return nil }
        return preferredAppAgentAssignments.first(where: { $0.bundleIdentifier == bundleIdentifier })?.agentID
    }

    func setPreferredAgent(_ agentID: UUID, for preset: KnownApplicationPreset) {
        if let index = preferredAppAgentAssignments.firstIndex(where: { $0.bundleIdentifier == preset.bundleIdentifier }) {
            preferredAppAgentAssignments[index].applicationName = preset.displayName
            preferredAppAgentAssignments[index].agentID = agentID
        } else {
            preferredAppAgentAssignments.append(
                .init(
                    applicationName: preset.displayName,
                    bundleIdentifier: preset.bundleIdentifier,
                    agentID: agentID
                )
            )
        }
    }

    func clearPreferredAgent(for preset: KnownApplicationPreset) {
        preferredAppAgentAssignments.removeAll { $0.bundleIdentifier == preset.bundleIdentifier }
    }

    func effectiveAgentShortcuts(for preset: KnownApplicationPreset) -> [AgentShortcutAssignment] {
        effectiveAgentShortcuts(forBundleIdentifier: preset.bundleIdentifier)
    }

    func effectiveAgentShortcuts(for application: FrontmostApplicationInfo?) -> [AgentShortcutAssignment] {
        effectiveAgentShortcuts(forBundleIdentifier: application?.bundleIdentifier)
    }

    func effectiveAgentShortcuts(forBundleIdentifier bundleIdentifier: String?) -> [AgentShortcutAssignment] {
        let scopedShortcuts = bundleIdentifier.flatMap { bundleIdentifier in
            agentShortcutAssignments.filter { $0.bundleIdentifier == bundleIdentifier }
        } ?? []
        let enabledGlobalShortcuts = globalAgentShortcuts.filter {
            isGlobalAgentEnabled($0.agentID, forBundleIdentifier: bundleIdentifier)
        }
        return scopedShortcuts + enabledGlobalShortcuts
    }

    func effectiveWorkflowShortcuts(for preset: KnownApplicationPreset) -> [WorkflowShortcutAssignment] {
        effectiveWorkflowShortcuts(forBundleIdentifier: preset.bundleIdentifier)
    }

    func effectiveWorkflowShortcuts(for application: FrontmostApplicationInfo?) -> [WorkflowShortcutAssignment] {
        effectiveWorkflowShortcuts(forBundleIdentifier: application?.bundleIdentifier)
    }

    func effectiveWorkflowShortcuts(forBundleIdentifier bundleIdentifier: String?) -> [WorkflowShortcutAssignment] {
        let scopedShortcuts = bundleIdentifier.flatMap { bundleIdentifier in
            workflowShortcutAssignments.filter { $0.bundleIdentifier == bundleIdentifier }
        } ?? []
        let enabledGlobalShortcuts = globalWorkflowShortcuts.filter {
            isGlobalWorkflowEnabled($0.workflowID, forBundleIdentifier: bundleIdentifier)
        }
        return scopedShortcuts + enabledGlobalShortcuts
    }

    func effectiveAssignment(
        for preset: KnownApplicationPreset,
        preferredAgentID explicitPreferredAgentID: UUID? = nil
    ) -> AgentShortcutAssignment? {
        effectiveAssignment(
            forBundleIdentifier: preset.bundleIdentifier,
            preferredAgentID: explicitPreferredAgentID
        )
    }

    func effectiveAssignment(
        for application: FrontmostApplicationInfo?,
        preferredAgentID explicitPreferredAgentID: UUID? = nil
    ) -> AgentShortcutAssignment? {
        effectiveAssignment(
            forBundleIdentifier: application?.bundleIdentifier,
            preferredAgentID: explicitPreferredAgentID
        )
    }

    func effectiveAssignment(
        forBundleIdentifier bundleIdentifier: String?,
        preferredAgentID explicitPreferredAgentID: UUID? = nil
    ) -> AgentShortcutAssignment? {
        let effectiveAssignments = effectiveAgentShortcuts(forBundleIdentifier: bundleIdentifier)
        guard !effectiveAssignments.isEmpty else { return nil }

        if let explicitPreferredAgentID,
           let preferredAssignment = effectiveAssignments.first(where: { $0.agentID == explicitPreferredAgentID }) {
            return preferredAssignment
        }

        if let storedPreferredAgentID = preferredAgentID(forBundleIdentifier: bundleIdentifier),
           let preferredAssignment = effectiveAssignments.first(where: { $0.agentID == storedPreferredAgentID }) {
            return preferredAssignment
        }

        return effectiveAssignments.first
    }

    func isGlobalAgentEnabled(_ agentID: UUID, for preset: KnownApplicationPreset) -> Bool {
        isGlobalAgentEnabled(agentID, forBundleIdentifier: preset.bundleIdentifier)
    }

    func isGlobalWorkflowEnabled(_ workflowID: UUID, for preset: KnownApplicationPreset) -> Bool {
        isGlobalWorkflowEnabled(workflowID, forBundleIdentifier: preset.bundleIdentifier)
    }

    @discardableResult
    func setGlobalAgentEnabled(_ enabled: Bool, agentID: UUID, for preset: KnownApplicationPreset) -> Bool {
        if enabled {
            guard canEnableGlobalAgent(agentID, for: preset) else { return false }
            disabledGlobalAgentAssignments.removeAll {
                $0.bundleIdentifier == preset.bundleIdentifier && $0.agentID == agentID
            }
            return true
        }

        let alreadyDisabled = disabledGlobalAgentAssignments.contains {
            $0.bundleIdentifier == preset.bundleIdentifier && $0.agentID == agentID
        }
        guard !alreadyDisabled else { return true }

        disabledGlobalAgentAssignments.append(
            .init(
                applicationName: preset.displayName,
                bundleIdentifier: preset.bundleIdentifier,
                agentID: agentID
            )
        )
        return true
    }

    func canEnableGlobalAgent(_ agentID: UUID, for preset: KnownApplicationPreset) -> Bool {
        guard let assignment = globalAgentShortcut(for: agentID) else { return false }
        return globalConflictHint(for: resolvedRule(for: assignment), in: preset) == nil
    }

    func globalAgentConflictHint(agentID: UUID, for preset: KnownApplicationPreset) -> String? {
        guard let assignment = globalAgentShortcut(for: agentID) else { return nil }
        return globalConflictHint(for: resolvedRule(for: assignment), in: preset)
    }

    @discardableResult
    func setGlobalWorkflowEnabled(_ enabled: Bool, workflowID: UUID, for preset: KnownApplicationPreset) -> Bool {
        if enabled {
            guard canEnableGlobalWorkflow(workflowID, for: preset) else { return false }
            disabledGlobalWorkflowAssignments.removeAll {
                $0.bundleIdentifier == preset.bundleIdentifier && $0.workflowID == workflowID
            }
            return true
        }

        let alreadyDisabled = disabledGlobalWorkflowAssignments.contains {
            $0.bundleIdentifier == preset.bundleIdentifier && $0.workflowID == workflowID
        }
        guard !alreadyDisabled else { return true }

        disabledGlobalWorkflowAssignments.append(
            .init(
                applicationName: preset.displayName,
                bundleIdentifier: preset.bundleIdentifier,
                workflowID: workflowID
            )
        )
        return true
    }

    func canEnableGlobalWorkflow(_ workflowID: UUID, for preset: KnownApplicationPreset) -> Bool {
        guard let assignment = globalWorkflowShortcut(for: workflowID) else { return false }
        return globalConflictHint(for: resolvedRule(for: assignment), in: preset) == nil
    }

    func globalWorkflowConflictHint(workflowID: UUID, for preset: KnownApplicationPreset) -> String? {
        guard let assignment = globalWorkflowShortcut(for: workflowID) else { return nil }
        return globalConflictHint(for: resolvedRule(for: assignment), in: preset)
    }

    @discardableResult
    func addGlobalAgentShortcut(agentID: UUID) -> AgentShortcutAssignment {
        if let existing = globalAgentShortcut(for: agentID) {
            return existing
        }
        let assignment = AgentShortcutAssignment(agentID: agentID, mode: .keyboardShortcut)
        agentShortcutAssignments.append(assignment)
        return assignment
    }

    @discardableResult
    func addAgentShortcut(for preset: KnownApplicationPreset, agentID: UUID) -> AgentShortcutAssignment {
        let assignment = AgentShortcutAssignment(
            applicationName: preset.displayName,
            bundleIdentifier: preset.bundleIdentifier,
            agentID: agentID,
            mode: .keyboardShortcut
        )
        agentShortcutAssignments.append(assignment)
        return assignment
    }

    @discardableResult
    func addGlobalWorkflowShortcut(workflowID: UUID) -> WorkflowShortcutAssignment {
        if let existing = globalWorkflowShortcut(for: workflowID) {
            return existing
        }
        let assignment = WorkflowShortcutAssignment(workflowID: workflowID, mode: .keyboardShortcut)
        workflowShortcutAssignments.append(assignment)
        return assignment
    }

    @discardableResult
    func addWorkflowShortcut(for preset: KnownApplicationPreset, workflowID: UUID) -> WorkflowShortcutAssignment {
        let assignment = WorkflowShortcutAssignment(
            applicationName: preset.displayName,
            bundleIdentifier: preset.bundleIdentifier,
            workflowID: workflowID,
            mode: .keyboardShortcut
        )
        workflowShortcutAssignments.append(assignment)
        return assignment
    }

    func updateAgentShortcut(_ assignmentID: UUID, agentID: UUID) {
        guard let index = agentShortcutAssignments.firstIndex(where: { $0.id == assignmentID }) else { return }
        agentShortcutAssignments[index].agentID = agentID
    }

    func updateAgentShortcutMode(_ assignmentID: UUID, mode: ShortcutMode) {
        guard let index = agentShortcutAssignments.firstIndex(where: { $0.id == assignmentID }) else { return }
        let assignment = agentShortcutAssignments[index]
        guard mode != .fnKey || canUseMode(mode, for: resolvedRule(for: assignment)) else { return }

        shortcutConflictMessages[assignmentID] = nil
        agentShortcutAssignments[index].mode = mode
        if mode == .fnKey {
            resetTriggerShortcuts([keyboardShortcutName(for: assignment)])
        }
    }

    func updateWorkflowShortcut(_ assignmentID: UUID, workflowID: UUID) {
        guard let index = workflowShortcutAssignments.firstIndex(where: { $0.id == assignmentID }) else { return }
        workflowShortcutAssignments[index].workflowID = workflowID
    }

    func updateWorkflowShortcutMode(_ assignmentID: UUID, mode: ShortcutMode) {
        guard let index = workflowShortcutAssignments.firstIndex(where: { $0.id == assignmentID }) else { return }
        let assignment = workflowShortcutAssignments[index]
        guard mode != .fnKey || canUseMode(mode, for: resolvedRule(for: assignment)) else { return }

        shortcutConflictMessages[assignmentID] = nil
        workflowShortcutAssignments[index].mode = mode
        if mode == .fnKey {
            resetTriggerShortcuts([keyboardShortcutName(for: assignment)])
        }
    }

    func removeAgentShortcut(_ assignmentID: UUID, clearShortcut: Bool = true) {
        guard let assignment = agentShortcutAssignments.first(where: { $0.id == assignmentID }) else { return }
        agentShortcutAssignments.removeAll { $0.id == assignmentID }
        shortcutConflictMessages.removeValue(forKey: assignmentID)
        suppressedRecorderResetAssignmentIDs.remove(assignmentID)
        if clearShortcut || KeyboardShortcuts.getShortcut(for: keyboardShortcutName(for: assignment)) != nil {
            resetTriggerShortcuts([keyboardShortcutName(for: assignment)])
        }
    }

    func removeApplicationRules(_ scope: ApplicationRuleScope) {
        if scope.includes(pendingFnTarget?.application.bundleIdentifier) { pendingFnTarget = nil }
        let legacy = assignments.filter { scope.includes($0.bundleIdentifier) }
        if !legacy.isEmpty {
            assignments.removeAll { scope.includes($0.bundleIdentifier) }
            resetTriggerShortcuts(legacy.map { keyboardShortcutName(forBundleIdentifier: $0.bundleIdentifier) })
        }
        let agents = agentShortcutAssignments
        let workflows = workflowShortcutAssignments
        let keptAgents = agents.filter { !scope.includes($0.bundleIdentifier) }
        let keptWorkflows = workflows.filter { !scope.includes($0.bundleIdentifier) }
        if keptAgents.count != agents.count {
            agentShortcutAssignments = keptAgents
            resetRemovedShortcuts(from: agents, keeping: keptAgents)
        }
        if keptWorkflows.count != workflows.count {
            workflowShortcutAssignments = keptWorkflows
            resetRemovedWorkflowShortcuts(from: workflows, keeping: keptWorkflows)
        }
        preferredAppAgentAssignments.removeAll { scope.includes($0.bundleIdentifier) }
        disabledGlobalAgentAssignments.removeAll { scope.includes($0.bundleIdentifier) }
        disabledGlobalWorkflowAssignments.removeAll { scope.includes($0.bundleIdentifier) }
    }

    func removeAgentShortcuts(forAgentID agentID: UUID, clearShortcut: Bool = true) {
        let matchingAssignments = agentShortcutAssignments.filter { $0.agentID == agentID }
        agentShortcutAssignments.removeAll { $0.agentID == agentID }
        disabledGlobalAgentAssignments.removeAll { $0.agentID == agentID }
        preferredAppAgentAssignments.removeAll { $0.agentID == agentID }
        matchingAssignments.forEach { assignment in
            shortcutConflictMessages.removeValue(forKey: assignment.id)
            suppressedRecorderResetAssignmentIDs.remove(assignment.id)
        }
        if clearShortcut {
            resetTriggerShortcuts(matchingAssignments.map { keyboardShortcutName(for: $0) })
        }
    }

    func removeWorkflowShortcut(_ assignmentID: UUID, clearShortcut: Bool = true) {
        guard let assignment = workflowShortcutAssignments.first(where: { $0.id == assignmentID }) else { return }
        workflowShortcutAssignments.removeAll { $0.id == assignmentID }
        shortcutConflictMessages.removeValue(forKey: assignmentID)
        suppressedRecorderResetAssignmentIDs.remove(assignmentID)
        if clearShortcut || KeyboardShortcuts.getShortcut(for: keyboardShortcutName(for: assignment)) != nil {
            resetTriggerShortcuts([keyboardShortcutName(for: assignment)])
        }
    }

    func removeWorkflowShortcuts(forWorkflowID workflowID: UUID, clearShortcut: Bool = true) {
        let matchingAssignments = workflowShortcutAssignments.filter { $0.workflowID == workflowID }
        workflowShortcutAssignments.removeAll { $0.workflowID == workflowID }
        disabledGlobalWorkflowAssignments.removeAll { $0.workflowID == workflowID }
        matchingAssignments.forEach { assignment in
            shortcutConflictMessages.removeValue(forKey: assignment.id)
            suppressedRecorderResetAssignmentIDs.remove(assignment.id)
        }
        if clearShortcut {
            resetTriggerShortcuts(matchingAssignments.map { keyboardShortcutName(for: $0) })
        }
    }

    func keyboardShortcutName(for preset: KnownApplicationPreset) -> KeyboardShortcuts.Name {
        keyboardShortcutName(forBundleIdentifier: preset.bundleIdentifier)
    }

    func keyboardShortcutName(forBundleIdentifier bundleIdentifier: String) -> KeyboardShortcuts.Name {
        .oneclickAIAppTrigger(bundleIdentifier: bundleIdentifier)
    }

    func keyboardShortcutName(for assignment: AgentShortcutAssignment) -> KeyboardShortcuts.Name {
        .oneclickAIAgentTrigger(shortcutID: assignment.id)
    }

    func keyboardShortcutName(for assignment: WorkflowShortcutAssignment) -> KeyboardShortcuts.Name {
        .oneclickAIWorkflowTrigger(shortcutID: assignment.id)
    }

    func shortcutDescription(for preset: KnownApplicationPreset) -> String {
        globalShortcutDescription
    }

    func shortcutDescription(for assignment: AgentShortcutAssignment) -> String {
        shortcutDescription(for: resolvedRule(for: assignment))
    }

    func shortcutDescription(for assignment: WorkflowShortcutAssignment) -> String {
        shortcutDescription(for: resolvedRule(for: assignment))
    }

    func canSelectFn(for assignment: AgentShortcutAssignment) -> Bool {
        canUseMode(.fnKey, for: resolvedRule(for: assignment))
    }

    func canSelectFn(for assignment: WorkflowShortcutAssignment) -> Bool {
        canUseMode(.fnKey, for: resolvedRule(for: assignment))
    }

    func fnUsageHint(for assignment: AgentShortcutAssignment) -> String? {
        fnUsageHint(for: resolvedRule(for: assignment))
    }

    func fnUsageHint(for assignment: WorkflowShortcutAssignment) -> String? {
        fnUsageHint(for: resolvedRule(for: assignment))
    }

    func shortcutConflictHint(for assignment: AgentShortcutAssignment) -> String? {
        shortcutConflictMessages[assignment.id]
    }

    func hasShortcutConflict(for assignment: AgentShortcutAssignment) -> Bool {
        shortcutConflictMessages[assignment.id] != nil
    }

    func shortcutConflictHint(for assignment: WorkflowShortcutAssignment) -> String? {
        shortcutConflictMessages[assignment.id]
    }

    func hasShortcutConflict(for assignment: WorkflowShortcutAssignment) -> Bool {
        shortcutConflictMessages[assignment.id] != nil
    }

    func handleKeyboardShortcutRecorderChange(
        for assignment: AgentShortcutAssignment,
        shortcut: KeyboardShortcuts.Shortcut?
    ) {
        handleKeyboardShortcutRecorderChange(
            assignmentID: assignment.id,
            rule: resolvedRule(for: assignment),
            shortcut: shortcut
        )
    }

    func handleKeyboardShortcutRecorderChange(
        for assignment: WorkflowShortcutAssignment,
        shortcut: KeyboardShortcuts.Shortcut?
    ) {
        handleKeyboardShortcutRecorderChange(
            assignmentID: assignment.id,
            rule: resolvedRule(for: assignment),
            shortcut: shortcut
        )
    }

    func shortcutSummary(for preset: KnownApplicationPreset) -> String {
        effectiveShortcutDescription(forBundleIdentifier: preset.bundleIdentifier)
    }

    func effectiveShortcutDescription(for application: FrontmostApplicationInfo?) -> String {
        effectiveShortcutDescription(forBundleIdentifier: application?.bundleIdentifier)
    }

    func effectiveShortcutSummary(for application: FrontmostApplicationInfo?) -> String {
        effectiveShortcutDescription(for: application)
    }

    func effectiveMode(for application: FrontmostApplicationInfo?) -> ShortcutMode {
        .keyboardShortcut
    }

    private var resolvedRules: [ResolvedRule] {
        agentShortcutAssignments.map { resolvedRule(for: $0) } +
        workflowShortcutAssignments.map { resolvedRule(for: $0) }
    }

    private func resolvedRule(for assignment: AgentShortcutAssignment) -> ResolvedRule {
        .init(
            assignmentID: assignment.id,
            applicationName: assignment.applicationName,
            bundleIdentifier: assignment.bundleIdentifier,
            target: .agent(assignment.agentID),
            mode: assignment.mode
        )
    }

    private func resolvedRule(for assignment: WorkflowShortcutAssignment) -> ResolvedRule {
        .init(
            assignmentID: assignment.id,
            applicationName: assignment.applicationName,
            bundleIdentifier: assignment.bundleIdentifier,
            target: .workflow(assignment.workflowID),
            mode: assignment.mode
        )
    }

    private func shortcutDescription(for rule: ResolvedRule) -> String {
        switch rule.mode {
        case .fnKey:
            return ShortcutMode.fnKey.displayName
        case .keyboardShortcut:
            return keyboardShortcut(for: rule)?.description ?? tr("待录制")
        }
    }

    private func handleKeyboardShortcutRecorderChange(
        assignmentID: UUID,
        rule: ResolvedRule,
        shortcut: KeyboardShortcuts.Shortcut?
    ) {
        // The recorder saves before notifying us. Include any conflict reset below,
        // without clearing the message explaining why that shortcut disappeared.
        defer { refreshShortcutState(updateConflicts: false) }
        // A programmatic reset can be silent. Never discard the user's next recorded key.
        if suppressedRecorderResetAssignmentIDs.remove(assignmentID) != nil, shortcut == nil {
            return
        }

        shortcutConflictMessages[assignmentID] = nil

        guard rule.mode == .keyboardShortcut, let shortcut else { return }
        let conflictMessage: String
        if let message = keyboardShortcutConflictMessage(for: rule, shortcut: shortcut) {
            conflictMessage = message
        } else if paletteBinding.availableShortcut == shortcut {
            conflictMessage = tr("这个快捷键已用于打开动作面板，请改用其他组合键。")
        } else if resultFocusBinding.availableShortcut == shortcut {
            conflictMessage = tr("该组合键已用于聚焦结果，请改用其他快捷键。")
        } else if ResultFocusBinding.fixedPanelKeys.contains(shortcut) || ResultKeyBinding.matchesAny(shortcut) {
            conflictMessage = tr("该组合键已用于结果窗口操作，请改用其他快捷键。")
        } else {
            return
        }

        shortcutConflictMessages[assignmentID] = conflictMessage
        suppressedRecorderResetAssignmentIDs.insert(assignmentID)
        KeyboardShortcuts.setShortcut(nil, for: keyboardShortcutName(for: rule))
    }

    private func effectiveShortcutDescription(forBundleIdentifier bundleIdentifier: String?) -> String {
        let count = effectiveAgentShortcuts(forBundleIdentifier: bundleIdentifier).count +
            effectiveWorkflowShortcuts(forBundleIdentifier: bundleIdentifier).count
        return count == 0 ? tr("未配置规则") : tr("\(count) 条规则")
    }

    private func enableFnMonitor(_ enabled: Bool) -> Bool {
        if enabled {
            if fnMonitor == nil {
                let monitor = FnKeyEventTap()
                monitor.gesture.onPress = { [weak self] in self?.handleFnPress() ?? false }
                monitor.gesture.onRelease = { [weak self] in self?.handleFnRelease() }
                monitor.gesture.onCancel = { [weak self] in self?.pendingFnTarget = nil }
                fnMonitor = monitor
            }
            return fnMonitor?.start() ?? false
        } else {
            fnMonitor?.stop()
            return false
        }
    }

    private func handleFnPress() -> Bool {
        guard !paletteIsPresented, !isRecording, pendingFnTarget == nil else { return false }
        guard let application = currentFrontmostApplication(),
              let target = resolvedFnTriggerTarget(for: application) else { return false }
        pendingFnTarget = (target, application)
        return true
    }

    private func handleFnRelease() {
        guard let pendingFnTarget else { return }
        self.pendingFnTarget = nil
        guard !paletteIsPresented, !isRecording, FrontmostApplication.isCurrent(pendingFnTarget.application) else { return }
        onTrigger?(pendingFnTarget.target, pendingFnTarget.application)
    }

    private func currentFrontmostApplication() -> FrontmostApplicationInfo? {
        FrontmostApplication.current(excludingSelf: true)
    }

    private func handleAgentKeyboardShortcutTrigger(for assignmentID: UUID) {
        guard let assignment = agentShortcutAssignments.first(where: { $0.id == assignmentID }) else { return }
        handleKeyboardShortcutTrigger(for: resolvedRule(for: assignment))
    }

    private func handleWorkflowKeyboardShortcutTrigger(for assignmentID: UUID) {
        guard let assignment = workflowShortcutAssignments.first(where: { $0.id == assignmentID }) else { return }
        handleKeyboardShortcutTrigger(for: resolvedRule(for: assignment))
    }

    private func handleKeyboardShortcutTrigger(for rule: ResolvedRule) {
        guard !paletteIsPresented, !isRecording, rule.mode == .keyboardShortcut else { return }
        let application = currentFrontmostApplication()

        if let bundleIdentifier = rule.bundleIdentifier, !bundleIdentifier.isEmpty {
            guard application?.bundleIdentifier == bundleIdentifier else { return }
        } else if !isRuleEnabled(rule.target, forBundleIdentifier: application?.bundleIdentifier) {
            return
        } else if let description = keyboardShortcut(for: rule)?.description,
                  currentAppHasScopedShortcutConflict(matching: description, application: application) {
            return
        }

        if let application { onTrigger?(rule.target, application) }
    }

    private func currentAppHasScopedShortcutConflict(
        matching shortcutDescription: String,
        application: FrontmostApplicationInfo?
    ) -> Bool {
        guard let bundleIdentifier = application?.bundleIdentifier else { return false }
        return scopedRules(forBundleIdentifier: bundleIdentifier).contains {
            keyboardShortcut(for: $0)?.description == shortcutDescription
        }
    }

    private func syncAgentKeyboardShortcutHandlers() {
        for assignment in agentShortcutAssignments where assignment.mode == .keyboardShortcut {
            let assignmentID = assignment.id
            guard registeredAgentShortcutIDs.insert(assignmentID).inserted else { continue }
            let name = keyboardShortcutName(for: assignment)
            KeyboardShortcuts.onKeyUp(for: name) { [weak self] in
                self?.handleAgentKeyboardShortcutTrigger(for: assignmentID)
            }
        }
    }

    private func syncWorkflowKeyboardShortcutHandlers() {
        for assignment in workflowShortcutAssignments where assignment.mode == .keyboardShortcut {
            let assignmentID = assignment.id
            guard registeredWorkflowShortcutIDs.insert(assignmentID).inserted else { continue }
            let name = keyboardShortcutName(for: assignment)
            KeyboardShortcuts.onKeyUp(for: name) { [weak self] in
                self?.handleWorkflowKeyboardShortcutTrigger(for: assignmentID)
            }
        }
    }

    private func sanitizedAgentShortcutAssignments(from assignments: [AgentShortcutAssignment]) -> [AgentShortcutAssignment] {
        var seenGlobalAgentIDs = Set<UUID>()
        var seenGlobalFn = workflowShortcutAssignments.contains { $0.isGlobal && $0.mode == .fnKey }
        var seenScopedFnBundleIdentifiers = Set(
            workflowShortcutAssignments.compactMap { assignment -> String? in
                guard !assignment.isGlobal, assignment.mode == .fnKey else { return nil }
                return assignment.bundleIdentifier
            }
        )
        var seenScopedAgentIDsByBundleIdentifier: [String: Set<UUID>] = [:]
        var sanitized: [AgentShortcutAssignment] = []
        sanitized.reserveCapacity(assignments.count)

        for assignment in assignments {
            var normalized = assignment

            if assignment.isGlobal {
                guard seenGlobalAgentIDs.insert(assignment.agentID).inserted else { continue }
                if normalized.mode == .fnKey {
                    if seenGlobalFn {
                        normalized.mode = .keyboardShortcut
                    } else {
                        seenGlobalFn = true
                    }
                }
            } else if let bundleIdentifier = normalized.bundleIdentifier, !bundleIdentifier.isEmpty {
                var seenAgentIDs = seenScopedAgentIDsByBundleIdentifier[bundleIdentifier, default: []]
                guard seenAgentIDs.insert(normalized.agentID).inserted else { continue }
                seenScopedAgentIDsByBundleIdentifier[bundleIdentifier] = seenAgentIDs

                if normalized.mode == .fnKey,
                   !seenScopedFnBundleIdentifiers.insert(bundleIdentifier).inserted {
                    normalized.mode = .keyboardShortcut
                }
            }

            sanitized.append(normalized)
        }

        return sanitized
    }

    private func sanitizedWorkflowShortcutAssignments(from assignments: [WorkflowShortcutAssignment]) -> [WorkflowShortcutAssignment] {
        var seenGlobalWorkflowIDs = Set<UUID>()
        var seenGlobalFn = agentShortcutAssignments.contains { $0.isGlobal && $0.mode == .fnKey }
        var seenScopedFnBundleIdentifiers = Set(
            agentShortcutAssignments.compactMap { assignment -> String? in
                guard !assignment.isGlobal, assignment.mode == .fnKey else { return nil }
                return assignment.bundleIdentifier
            }
        )
        var seenScopedWorkflowIDsByBundleIdentifier: [String: Set<UUID>] = [:]
        var sanitized: [WorkflowShortcutAssignment] = []
        sanitized.reserveCapacity(assignments.count)

        for assignment in assignments {
            var normalized = assignment

            if assignment.isGlobal {
                guard seenGlobalWorkflowIDs.insert(assignment.workflowID).inserted else { continue }
                if normalized.mode == .fnKey {
                    if seenGlobalFn {
                        normalized.mode = .keyboardShortcut
                    } else {
                        seenGlobalFn = true
                    }
                }
            } else if let bundleIdentifier = normalized.bundleIdentifier, !bundleIdentifier.isEmpty {
                var seenWorkflowIDs = seenScopedWorkflowIDsByBundleIdentifier[bundleIdentifier, default: []]
                guard seenWorkflowIDs.insert(normalized.workflowID).inserted else { continue }
                seenScopedWorkflowIDsByBundleIdentifier[bundleIdentifier] = seenWorkflowIDs

                if normalized.mode == .fnKey,
                   !seenScopedFnBundleIdentifiers.insert(bundleIdentifier).inserted {
                    normalized.mode = .keyboardShortcut
                }
            }

            sanitized.append(normalized)
        }

        return sanitized
    }

    private func sanitizedDisabledGlobalAgentAssignments(
        from assignments: [AppDisabledGlobalAgentAssignment]
    ) -> [AppDisabledGlobalAgentAssignment] {
        let globalAgentIDs = Set(globalAgentShortcuts.map(\.agentID))
        var seenIDs = Set<String>()

        return assignments.compactMap { assignment in
            guard globalAgentIDs.contains(assignment.agentID) else { return nil }
            guard seenIDs.insert(assignment.id).inserted else { return nil }
            return assignment
        }
    }

    private func sanitizedPreferredAppAgentAssignments(
        from assignments: [AppPreferredAgentAssignment]
    ) -> [AppPreferredAgentAssignment] {
        guard !AIAgentManager.shared.isDamaged else { return assignments }
        let configuredAgentIDs = Set(AIAgentManager.shared.agents.map(\.id))
        var seenBundleIdentifiers = Set<String>()

        return assignments.compactMap { assignment in
            guard configuredAgentIDs.contains(assignment.agentID) else { return nil }
            guard seenBundleIdentifiers.insert(assignment.bundleIdentifier).inserted else { return nil }
            return assignment
        }
    }

    private func sanitizedDisabledGlobalWorkflowAssignments(
        from assignments: [AppDisabledGlobalWorkflowAssignment]
    ) -> [AppDisabledGlobalWorkflowAssignment] {
        let globalWorkflowIDs = Set(globalWorkflowShortcuts.map(\.workflowID))
        var seenIDs = Set<String>()

        return assignments.compactMap { assignment in
            guard globalWorkflowIDs.contains(assignment.workflowID) else { return nil }
            guard seenIDs.insert(assignment.id).inserted else { return nil }
            return assignment
        }
    }

    private func refreshShortcutState(updateConflicts: Bool = true) {
        var nextMessages: [UUID: String] = [:]
        var setup = ShortcutSetup()
        for rule in resolvedRules {
            let shortcut = rule.mode == .keyboardShortcut ? keyboardShortcut(for: rule) : nil
            setup.include(rule.target, mode: rule.mode, recorded: shortcut != nil)
            guard updateConflicts, let shortcut,
                  let conflictMessage = keyboardShortcutConflictMessage(for: rule, shortcut: shortcut)
            else {
                continue
            }
            nextMessages[rule.assignmentID] = conflictMessage
        }

        if configuredShortcuts != setup { configuredShortcuts = setup }
        if updateConflicts { shortcutConflictMessages = nextMessages }
        refreshResultFocusShortcut()
    }

    private func resetRemovedShortcuts(from original: [AgentShortcutAssignment], keeping sanitized: [AgentShortcutAssignment]) {
        let keptIDs = Set(sanitized.map(\.id))
        let removedAssignments = original.filter { !keptIDs.contains($0.id) }
        removedAssignments.forEach { assignment in
            shortcutConflictMessages.removeValue(forKey: assignment.id)
            suppressedRecorderResetAssignmentIDs.remove(assignment.id)
            KeyboardShortcuts.reset(keyboardShortcutName(for: assignment))
        }
    }

    private func resetRemovedWorkflowShortcuts(from original: [WorkflowShortcutAssignment], keeping sanitized: [WorkflowShortcutAssignment]) {
        let keptIDs = Set(sanitized.map(\.id))
        let removedAssignments = original.filter { !keptIDs.contains($0.id) }
        removedAssignments.forEach { assignment in
            shortcutConflictMessages.removeValue(forKey: assignment.id)
            suppressedRecorderResetAssignmentIDs.remove(assignment.id)
            KeyboardShortcuts.reset(keyboardShortcutName(for: assignment))
        }
    }

    private func resetLegacyPrimaryTriggers(from legacyAssignments: [AppShortcutAssignment]) {
        KeyboardShortcuts.reset(.oneclickAITrigger)
        legacyAssignments.forEach { assignment in
            KeyboardShortcuts.reset(keyboardShortcutName(forBundleIdentifier: assignment.bundleIdentifier))
        }
        if !legacyAssignments.isEmpty {
            UserDefaultsStore.shared.saveCodable([AppShortcutAssignment](), forKey: PreferenceKeys.appShortcutAssignments)
        }
        UserDefaultsStore.shared.set(ShortcutMode.keyboardShortcut.rawValue, for: PreferenceKeys.shortcutMode)
    }

    private func sanitizeStoredKeyboardShortcuts() {
        var seenGlobalShortcuts = Set<KeyboardShortcuts.Shortcut>()
        var seenScopedShortcutsByBundleIdentifier: [String: Set<KeyboardShortcuts.Shortcut>] = [:]

        for rule in resolvedRules where rule.mode == .keyboardShortcut {
            let name = keyboardShortcutName(for: rule)
            guard let shortcut = KeyboardShortcuts.getShortcut(for: name) else { continue }

            if rule.isGlobal {
                if !seenGlobalShortcuts.insert(shortcut).inserted {
                    KeyboardShortcuts.setShortcut(nil, for: name)
                }
                continue
            }

            guard let bundleIdentifier = rule.bundleIdentifier, !bundleIdentifier.isEmpty else { continue }
            var seenScopedShortcuts = seenScopedShortcutsByBundleIdentifier[bundleIdentifier, default: []]
            if !seenScopedShortcuts.insert(shortcut).inserted {
                KeyboardShortcuts.setShortcut(nil, for: name)
            }
            seenScopedShortcutsByBundleIdentifier[bundleIdentifier] = seenScopedShortcuts
        }
    }

    private func resolvedFnTriggerTarget(for application: FrontmostApplicationInfo?) -> ExecutionTriggerTarget? {
        if let bundleIdentifier = application?.bundleIdentifier,
           let scopedRule = scopedRules(forBundleIdentifier: bundleIdentifier).first(where: { $0.mode == .fnKey }) {
            return scopedRule.target
        }

        return enabledGlobalRules(forBundleIdentifier: application?.bundleIdentifier).first(where: {
            $0.mode == .fnKey
        })?.target
    }

    private func canUseMode(_ mode: ShortcutMode, for rule: ResolvedRule) -> Bool {
        guard mode == .fnKey else { return true }

        if rule.isGlobal {
            return !resolvedRules.contains(where: {
                $0.assignmentID != rule.assignmentID &&
                $0.isGlobal &&
                $0.mode == .fnKey
            })
        }

        guard let bundleIdentifier = rule.bundleIdentifier, !bundleIdentifier.isEmpty else { return true }

        if enabledGlobalRules(forBundleIdentifier: bundleIdentifier).contains(where: {
            $0.assignmentID != rule.assignmentID && $0.mode == .fnKey
        }) {
            return false
        }

        return !scopedRules(forBundleIdentifier: bundleIdentifier).contains(where: {
            $0.assignmentID != rule.assignmentID && $0.mode == .fnKey
        })
    }

    private func fnUsageHint(for rule: ResolvedRule) -> String? {
        guard !canUseMode(.fnKey, for: rule) else { return nil }

        if rule.isGlobal {
            return tr("全局快捷键里只能有 1 条 Fn 规则。")
        }

        if let bundleIdentifier = rule.bundleIdentifier,
           enabledGlobalRules(forBundleIdentifier: bundleIdentifier).contains(where: {
               $0.assignmentID != rule.assignmentID && $0.mode == .fnKey
           }) {
            return tr("当前应用已启用一条全局 Fn 规则，请先关闭该全局规则或改用组合键。")
        }

        let scopeName = rule.applicationName ?? tr("当前应用")
        return tr("\(scopeName) 里只能有 1 条 Fn 规则。")
    }

    private func keyboardShortcutConflictMessage(
        for rule: ResolvedRule,
        shortcut: KeyboardShortcuts.Shortcut
    ) -> String? {
        if rule.isGlobal {
            if resolvedRules.contains(where: {
                $0.assignmentID != rule.assignmentID &&
                $0.isGlobal &&
                $0.mode == .keyboardShortcut &&
                keyboardShortcut(for: $0) == shortcut
            }) {
                return tr("该组合键已被其他全局规则使用，请改用其他快捷键。")
            }
            return nil
        }

        guard let bundleIdentifier = rule.bundleIdentifier, !bundleIdentifier.isEmpty else { return nil }

        if scopedRules(forBundleIdentifier: bundleIdentifier).contains(where: {
            $0.assignmentID != rule.assignmentID &&
            $0.mode == .keyboardShortcut &&
            keyboardShortcut(for: $0) == shortcut
        }) {
            return tr("该组合键已被当前应用的其他规则使用，请改用其他快捷键。")
        }

        if enabledGlobalRules(forBundleIdentifier: bundleIdentifier).contains(where: {
            $0.assignmentID != rule.assignmentID &&
            $0.mode == .keyboardShortcut &&
            keyboardShortcut(for: $0) == shortcut
        }) {
            return tr("该组合键已被当前应用里启用的全局规则占用，请先关闭该全局规则或改用其他快捷键。")
        }

        return nil
    }

    private func globalConflictHint(
        for rule: ResolvedRule,
        in preset: KnownApplicationPreset
    ) -> String? {
        let scopedRules = scopedRules(forBundleIdentifier: preset.bundleIdentifier)

        switch rule.mode {
        case .fnKey:
            if scopedRules.contains(where: { $0.mode == .fnKey }) {
                return tr("当前应用已有一条 Fn 应用专属规则，请先关闭它或改用组合键。")
            }
        case .keyboardShortcut:
            guard let globalShortcut = keyboardShortcut(for: rule) else { return nil }
            if scopedRules.contains(where: {
                $0.mode == .keyboardShortcut && keyboardShortcut(for: $0) == globalShortcut
            }) {
                return tr("当前应用已有相同快捷键的应用专属规则，请先修改或删除该规则。")
            }
        }

        return nil
    }

    private func scopedRules(forBundleIdentifier bundleIdentifier: String) -> [ResolvedRule] {
        resolvedRules.filter {
            !$0.isGlobal && $0.bundleIdentifier == bundleIdentifier
        }
    }

    private func enabledGlobalRules(forBundleIdentifier bundleIdentifier: String?) -> [ResolvedRule] {
        resolvedRules.filter {
            $0.isGlobal && isRuleEnabled($0.target, forBundleIdentifier: bundleIdentifier)
        }
    }

    private func keyboardShortcut(for rule: ResolvedRule) -> KeyboardShortcuts.Shortcut? {
        KeyboardShortcuts.getShortcut(for: keyboardShortcutName(for: rule))
    }

    private func keyboardShortcutName(for rule: ResolvedRule) -> KeyboardShortcuts.Name {
        switch rule.target {
        case .agent:
            return .oneclickAIAgentTrigger(shortcutID: rule.assignmentID)
        case .workflow:
            return .oneclickAIWorkflowTrigger(shortcutID: rule.assignmentID)
        }
    }

    private func isRuleEnabled(_ target: ExecutionTriggerTarget, forBundleIdentifier bundleIdentifier: String?) -> Bool {
        switch target {
        case .agent(let agentID):
            return isGlobalAgentEnabled(agentID, forBundleIdentifier: bundleIdentifier)
        case .workflow(let workflowID):
            return isGlobalWorkflowEnabled(workflowID, forBundleIdentifier: bundleIdentifier)
        }
    }

    private func isGlobalAgentEnabled(_ agentID: UUID, forBundleIdentifier bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else { return true }
        return !disabledGlobalAgentAssignments.contains {
            $0.bundleIdentifier == bundleIdentifier && $0.agentID == agentID
        }
    }

    private func isGlobalWorkflowEnabled(_ workflowID: UUID, forBundleIdentifier bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else { return true }
        return !disabledGlobalWorkflowAssignments.contains {
            $0.bundleIdentifier == bundleIdentifier && $0.workflowID == workflowID
        }
    }

    private struct ResolvedRule: Hashable {
        let assignmentID: UUID
        let applicationName: String?
        let bundleIdentifier: String?
        let target: ExecutionTriggerTarget
        let mode: ShortcutMode

        var isGlobal: Bool {
            bundleIdentifier?.isEmpty ?? true
        }
    }
}

/// A standalone Fn press is consumed only if the active application has a matching rule.
/// Non-Fn keys are always passed through, including hardware keys carrying the Fn flag.
struct FnKeyGesture {
    var onPress: (() -> Bool)?
    var onRelease: (() -> Void)?
    var onCancel: (() -> Void)?
    private var down = false
    private var consumed = false
    private var cancelled = false

    mutating func reset() {
        if consumed && !cancelled { onCancel?() }
        down = false
        consumed = false
        cancelled = false
    }

    mutating func shouldConsume(type: CGEventType, keyCode: Int64, flags: CGEventFlags) -> Bool {
        guard keyCode == 63 else {
            if down && consumed && !cancelled && (type == .keyDown || type == .flagsChanged) {
                cancelled = true
                onCancel?()
            }
            return false
        }
        let pressed = type == .keyDown || (type == .flagsChanged && flags.contains(.maskSecondaryFn))
        if pressed {
            if !down {
                down = true
                let modifiers: CGEventFlags = [.maskControl, .maskShift, .maskAlternate, .maskCommand]
                consumed = flags.intersection(modifiers).isEmpty && onPress?() == true
            }
            return consumed
        }
        let handled = consumed
        if consumed && !cancelled { onRelease?() }
        consumed = false
        reset()
        return handled
    }
}

final class FnKeyEventTap {
    var gesture = FnKeyGesture()

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    func start() -> Bool {
        guard eventTap == nil else { return true }

        let mask = CGEventMask(1 << UInt64(CGEventType.flagsChanged.rawValue)) |
            CGEventMask(1 << UInt64(CGEventType.keyDown.rawValue)) |
            CGEventMask(1 << UInt64(CGEventType.keyUp.rawValue))

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { proxy, type, event, refcon in
                let instance = Unmanaged<FnKeyEventTap>.fromOpaque(refcon!).takeUnretainedValue()
                return instance.handle(proxy: proxy, type: type, event: event)
            },
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        eventTap = tap
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        runLoopSource = nil
        eventTap = nil
        gesture.reset()
    }

    private func handle(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            gesture.reset()
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        return gesture.shouldConsume(type: type, keyCode: keyCode, flags: event.flags)
            ? nil : Unmanaged.passUnretained(event)
    }
}
