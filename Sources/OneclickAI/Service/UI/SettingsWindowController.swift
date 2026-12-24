import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var windowController: NSWindowController?
    private var workbench: WorkbenchModel?

    func openOffline(_ destination: WorkbenchModel.OfflineDestination) -> Bool {
        show()
        // An open review or file picker owns its drafts until dismissed.
        guard windowController?.window?.attachedSheet == nil, let workbench else { return false }
        return workbench.openOffline(destination)
    }

    private override init() {
        super.init()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleApplicationVisibilityChange),
            name: NSApplication.didHideNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleApplicationVisibilityChange),
            name: NSApplication.didUnhideNotification,
            object: nil
        )
    }

    // A menu command can switch tabs and trigger WorkbenchView.onDisappear.
    // Keep the active editor in front until the user finishes or cancels.
    static func canNavigate(hasSheet: Bool, leaving workbench: WorkbenchModel?) -> Bool {
        guard !hasSheet else { return false }
        guard let workbench else { return true }
        return !workbench.isRunning && workbench.comparison.readingFile == nil && workbench.readyForAction()
    }

    @discardableResult
    func show(leavingWorkbench: Bool = false, preparing navigate: () -> Void = {}) -> Bool {
        // Menu bar actions remain reachable while the window has a sheet.
        // Bring the dialog forward without changing its tab or selection.
        let allowed = Self.canNavigate(hasSheet: windowController?.window?.attachedSheet != nil,
                                       leaving: leavingWorkbench ? workbench : nil)
        if allowed { navigate() }
        if windowController == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1_036, height: 700),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "OneclickAI"
            window.contentMinSize = NSSize(width: 870, height: 560)
            window.center()
            window.isReleasedWhenClosed = false
            window.setFrameAutosaveName("OneclickAI.SettingsWindow")
            window.titlebarAppearsTransparent = true
            window.delegate = self
            let model = WorkbenchModel()
            workbench = model
            window.contentView = NSHostingView(rootView:
                SettingsView(workbench: model)
                    .environmentObject(AppState.shared)
                    .environmentObject(AIAgentManager.shared)
                    .environmentObject(ManagedApplicationsStore.shared)
                    .environmentObject(AIServiceRegistry.shared)
                    .environmentObject(HistoryStore.shared)
                    .environmentObject(HotkeyManager.shared)
                    .environmentObject(AutoSelectionManager.shared)
                    .environmentObject(ResultHandlingManager.shared)
                    .environmentObject(CustomWorkflowManager.shared)
            )
            windowController = NSWindowController(window: window)
        }

        syncActivationPolicy(showDockIcon: true)
        NSApp.activate(ignoringOtherApps: true)
        windowController?.showWindow(nil)
        windowController?.window?.makeKeyAndOrderFront(nil)
        return allowed
    }

    var isVisible: Bool {
        guard let window = windowController?.window else { return false }
        return window.isVisible && !window.isMiniaturized && !NSApp.isHidden
    }

    func windowWillClose(_ notification: Notification) {
        // Drop the in-memory workbench input and any credential editor when the window closes.
        workbench?.stop()
        workbench = nil
        windowController = nil
        DispatchQueue.main.async { [weak self] in
            if self?.isVisible != true { self?.syncActivationPolicy(showDockIcon: false) }
        }
    }

    func windowDidMiniaturize(_ notification: Notification) {
        syncActivationPolicy(showDockIcon: false)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        syncActivationPolicy(showDockIcon: true)
    }

    @objc
    private func handleApplicationVisibilityChange() {
        syncActivationPolicy(showDockIcon: isVisible)
    }

    private func syncActivationPolicy(showDockIcon: Bool) {
        let targetPolicy: NSApplication.ActivationPolicy = showDockIcon ? .regular : .accessory
        guard NSApp.activationPolicy() != targetPolicy else { return }
        NSApp.setActivationPolicy(targetPolicy)
    }
}
