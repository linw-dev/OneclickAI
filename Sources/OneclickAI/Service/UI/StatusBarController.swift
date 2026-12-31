import AppKit
import Combine
import SwiftUI

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    static let shared = StatusBarController()

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var updateReminder: AnyCancellable?
    private var launcher: StatusLauncherPanel?
    private var launchTarget: FrontmostApplicationInfo?
    private(set) var lastExternalApplication: FrontmostApplicationInfo?

    private override init() {
        super.init()
    }

    func setup() {
        lastExternalApplication = FrontmostApplication.current(excludingSelf: true)
        configureStatusItem()
        configurePopover()
        observeFrontmostApplication()
    }

    private func targetApplication() -> FrontmostApplicationInfo? {
        if let current = FrontmostApplication.current(excludingSelf: true) {
            lastExternalApplication = current
        }
        return lastExternalApplication
    }

    private func toggleLauncher(pressOrigin: CGPoint? = nil) {
        if launcher?.isVisible == true || popover.isShown {
            closePopover()
            return
        }
        ActionPaletteController.shared.dismiss()
        guard let button = statusItem.button, let window = button.window,
              let screen = window.screen else { return }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let target = targetApplication()
        let mode = ResultHandlingManager.shared.mode(for: target)
        let history = HistoryStore.shared
        let snapshot = StatusLauncherPanel.Context(
            catalog: .current(for: target), application: target?.displayName ?? tr("未检测到应用"),
            mode: mode == .showFloatingPanel ? tr("仅预览") : mode.displayName,
            historyCount: history.items.count, recording: history.isRecording,
            buttonFrame: rect, visibleFrame: screen.visibleFrame
        )
        if launcher == nil {
            let panel = StatusLauncherPanel()
            panel.onDismiss = { [weak self] in
                HotkeyManager.shared.setPalettePresented(false)
                self?.launchTarget = nil
                self?.statusItem.button?.highlight(false)
            }
            panel.onAction = { [weak self] id, keyboard in
                self?.perform(id, keyboard: keyboard)
            }
            launcher = panel
        }
        launchTarget = target
        button.highlight(true)
        HotkeyManager.shared.setPalettePresented(true)
        launcher?.present(snapshot, pressOrigin: pressOrigin)
    }

    private func perform(_ id: StatusCommand.ID, keyboard: Bool) {
        let target = launchTarget
        launcher?.dismissLauncher()
        let state = AppState.shared
        switch id {
        case .palette: state.openPalette(for: target)
        case .manual: state.openPalette(for: target, manual: true)
        case .agent(let agent):
            run(.agent(agent), in: target, keyboard: keyboard)
        case .workflow(let workflow):
            run(.workflow(workflow), in: target, keyboard: keyboard)
        case .setupAgents: state.openSettings(.agents)
        case .setupServices: state.openSettings(.services)
        case .setupWorkflows: state.openWorkflowSettings()
        case .cancel: state.cancelCurrentProcessing()
        case .permissions:
            state.refreshPermissionStatus(reloadHotkeyRegistration: false)
            if state.needsPermissionGuide { state.presentPermissionGuideIfNeeded() }
            else { state.openSettings(.general) }
        case .settings: state.openSettings(AppState.landingTab)
        case .history: state.openSettings(.history)
        case .details: showDetails(for: target)
        case .quit: NSApp.terminate(nil)
        case .more: break // handled within the panel
        }
    }

    private func run(_ trigger: ExecutionTriggerTarget, in target: FrontmostApplicationInfo?, keyboard: Bool) {
        let state = AppState.shared
        guard !state.isProcessing else {
            FloatingPanel.shared.showHint(text: tr("正在处理，请等待或先取消本次请求"))
            return
        }
        // AppState resolves this exact ID and revalidates access before reading any text.
        let recorder = HistoryStore.shared.recorder
        Task { @MainActor in
            await state.processSelectionFromStatusMenu(in: target, trigger: trigger, recorder: recorder,
                                                       fromKeyboard: keyboard)
        }
    }

    private func showDetails(for target: FrontmostApplicationInfo?) {
        lastExternalApplication = target
        AppState.shared.refreshPermissionStatus(reloadHotkeyRegistration: false)
        refreshPopoverContent()
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.becomeKey()
    }

    func closePopover() {
        launcher?.dismissLauncher()
        popover.performClose(nil)
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        updateReminder = SoftwareUpdates.shared.$availableVersion.sink { [weak button] version in
            let title = version.map { tr("发现新版本 \($0)") } ?? "OneclickAI"
            let image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: title)
            image?.isTemplate = true
            button?.image = image
            button?.setAccessibilityLabel(title)
            button?.toolTip = version == nil ? tr("单击打开快捷菜单，右键查看详情") : title
            button?.title = version == nil ? "" : "•"
            button?.imagePosition = version == nil ? .imageOnly : .imageLeading
        }
        button.target = self
        button.action = #selector(statusItemButtonTapped)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.appearsDisabled = false
        let gestures = StatusItemGestureView(frame: button.bounds)
        gestures.autoresizingMask = [.width, .height]
        gestures.setAccessibilityElement(false)
        gestures.press = { [weak self] point in self?.toggleLauncher(pressOrigin: point) }
        gestures.drag = { [weak self] point in self?.launcher?.dragStatusItem(to: point) }
        gestures.release = { [weak self] point in self?.launcher?.releaseStatusItem(at: point) }
        button.addSubview(gestures)
    }

    private func configurePopover() {
        popover.delegate = self
        // AppKit also tracks nested menus. A second global mouse monitor can
        // dismiss the popover before the user has selected a menu item.
        popover.behavior = .transient
        popover.animates = true
    }

    private func observeFrontmostApplication() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleApplicationDidActivate(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    private func refreshPopoverContent() {
        let rootView = StatusBarMenu(currentApplication: lastExternalApplication)
            .environmentObject(AppState.shared)
            .environmentObject(AIAgentManager.shared)
            .environmentObject(ManagedApplicationsStore.shared)
            .environmentObject(AIServiceRegistry.shared)
            .environmentObject(HistoryStore.shared)
            .environmentObject(HotkeyManager.shared)
            .environmentObject(AutoSelectionManager.shared)
            .environmentObject(ResultHandlingManager.shared)
            .environmentObject(CustomWorkflowManager.shared)

        popover.contentViewController = NSHostingController(rootView: rootView)
        popover.contentSize = StatusBarMenu.menuSize(hasHistory: !HistoryStore.shared.items.isEmpty)
    }

    @objc private func statusItemButtonTapped() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            launcher?.dismissLauncher()
            if popover.isShown { closePopover() }
            else { showDetails(for: targetApplication()) }
        } else {
            // Keyboard and VoiceOver activation of the native status button.
            toggleLauncher()
        }
    }

    @objc
    nonisolated private func handleApplicationDidActivate(_ notification: Notification) {
        guard
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
            application.bundleIdentifier != Bundle.main.bundleIdentifier
        else {
            return
        }

        let applicationInfo = FrontmostApplicationInfo(
            displayName: application.localizedName ?? application.bundleIdentifier ?? "Unknown App",
            bundleIdentifier: application.bundleIdentifier ?? "unknown.bundle.identifier",
            processIdentifier: application.processIdentifier
        )

        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.launchTarget?.processIdentifier != applicationInfo.processIdentifier {
                self.launcher?.dismissLauncher()
            }
            self.lastExternalApplication = applicationInfo
        }
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
    }
}

/// Preserve AppKit's native right-click, accessibility and command-drag behavior.
/// The receiving view owns the full down/drag/up sequence even outside its bounds.
final class StatusItemGestureView: NSView {
    var press: ((CGPoint) -> Void)?
    var drag: ((CGPoint) -> Void)?
    var release: ((CGPoint) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if let event = NSApp.currentEvent,
           (event.type == .rightMouseDown || event.type == .rightMouseUp ||
            !event.modifierFlags.intersection([.command, .control]).isEmpty) { return nil }
        return super.hitTest(point)
    }

    private func screenPoint(_ event: NSEvent) -> NSPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
    }

    override func mouseDown(with event: NSEvent) { press?(screenPoint(event)) }
    override func mouseDragged(with event: NSEvent) { drag?(screenPoint(event)) }
    override func mouseUp(with event: NSEvent) { release?(screenPoint(event)) }
}
