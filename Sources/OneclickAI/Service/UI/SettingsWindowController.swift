import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var windowController: NSWindowController?

    private var hasAttachedSheet: Bool { windowController?.window?.attachedSheet != nil }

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

    func show(preparing navigate: () -> Void) {
        // Menu bar actions remain reachable while the window has a sheet.
        // Bring the dialog forward without changing its tab or selection.
        if !hasAttachedSheet { navigate() }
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
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.backgroundColor = NSColor(Color.settingsSidebar)
            window.delegate = self
            window.contentView = NSHostingView(rootView:
                SettingsView()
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
    }

    var isVisible: Bool {
        guard let window = windowController?.window else { return false }
        return window.isVisible && !window.isMiniaturized && !NSApp.isHidden
    }

    func windowWillClose(_ notification: Notification) {
        // Drop any in-memory credential editor when the window closes.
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
