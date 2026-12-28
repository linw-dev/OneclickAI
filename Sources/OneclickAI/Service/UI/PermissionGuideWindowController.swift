import AppKit
import SwiftUI

@MainActor
final class PermissionGuideWindowController: NSObject, NSWindowDelegate {
    static let shared = PermissionGuideWindowController()

    private var window: NSWindow?

    private override init() { super.init() }

    func show(firstLaunch: Bool = false) {
        if window == nil {
            let guide = PermissionGuideView(firstLaunch: firstLaunch)
                .environmentObject(AppState.shared)
                .environmentObject(HotkeyManager.shared)
            let window = Self.makeWindow(content: guide)
            window.delegate = self
            if !firstLaunch {
                window.level = .floating
                window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            }
            window.center()
            self.window = window
        }

        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    static func makeWindow<Content: View>(content: Content) -> NSWindow {
        let host = NSHostingView(rootView: content)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: host.fittingSize),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = tr("OneclickAI 权限引导")
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.titlebarAppearsTransparent = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.contentView = host
        return window
    }

    func windowWillClose(_ notification: Notification) {
        AppState.shared.endPermissionGuide()
        window = nil
    }

    func close() {
        window?.close()
    }

    var isVisible: Bool { window?.isVisible == true }

    func yieldForPermissionPrompt() {
        // Keep the instructions above the workbench if macOS suppresses a repeat prompt.
        window?.level = .normal
    }
}
