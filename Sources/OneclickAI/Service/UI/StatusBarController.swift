import AppKit
import SwiftUI

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    static let shared = StatusBarController()

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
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

    func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    func showPopover() {
        if let current = FrontmostApplication.current(excludingSelf: true) {
            lastExternalApplication = current
        }
        AppState.shared.refreshPermissionStatus(reloadHotkeyRegistration: false)
        refreshPopoverContent()
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.becomeKey()
    }

    func closePopover() {
        popover.performClose(nil)
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.image = makeStatusBarImage()
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(statusItemButtonTapped)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.appearsDisabled = false
        if #available(macOS 14.0, *) {
            button.toolTip = "OneclickAI"
        }
    }

    private func configurePopover() {
        popover.delegate = self
        // AppKit also tracks nested menus. A second global mouse monitor can
        // dismiss the popover before the user has selected a menu item.
        popover.behavior = .transient
        popover.animates = true
    }

    private func makeStatusBarImage() -> NSImage? {
        let image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "OneclickAI")
        image?.isTemplate = true
        return image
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

    @objc
    nonisolated private func statusItemButtonTapped() {
        Task { @MainActor [weak self] in
            self?.togglePopover()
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
            self?.lastExternalApplication = applicationInfo
        }
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
    }
}
