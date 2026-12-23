import AppKit
import CoreGraphics
import SwiftUI

@MainActor
final class PermissionGuideWindowController {
    static let shared = PermissionGuideWindowController()

    private static let settingsBundleIdentifiers: Set<String> = [
        "com.apple.systempreferences",
        "com.apple.SystemSettings",
    ]

    private var windowController: NSWindowController?
    private var pendingReturnFromSystemSettings = false
    private var systemSettingsMonitorTask: Task<Void, Never>?

    private init() {}

    func show() {
        if windowController == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 540, height: 420),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = tr("OneclickAI 权限引导")
            window.center()
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = true
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true
            window.contentView = NSHostingView(
                rootView: PermissionGuideView()
                    .environmentObject(AppState.shared)
                    .environmentObject(HotkeyManager.shared)
            )
            windowController = NSWindowController(window: window)
        }

        windowController?.window?.level = .floating
        windowController?.window?.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        NSApp.activate(ignoringOtherApps: true)
        windowController?.showWindow(nil)
        windowController?.window?.makeKeyAndOrderFront(nil)
        windowController?.window?.orderFrontRegardless()
    }

    func close() {
        pendingReturnFromSystemSettings = false
        systemSettingsMonitorTask?.cancel()
        systemSettingsMonitorTask = nil
        windowController?.window?.close()
    }

    var isVisible: Bool {
        windowController?.window?.isVisible == true
    }

    func yieldForPermissionPrompt() {
        guard let window = windowController?.window, window.isVisible else { return }
        window.level = .normal
        window.orderBack(nil)
    }

    func prepareForSystemSettingsReturn(requireInitialSettingsAppearance: Bool = false) {
        guard isVisible else { return }
        pendingReturnFromSystemSettings = true
        systemSettingsMonitorTask?.cancel()
        systemSettingsMonitorTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let startTime = Date()
            var hasObservedSystemSettings = false

            while !Task.isCancelled, self.pendingReturnFromSystemSettings {
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled else { break }

                let frontmostApplication = NSWorkspace.shared.frontmostApplication
                let bundleIdentifier = frontmostApplication?.bundleIdentifier ?? ""
                let stillInSystemSettings = Self.settingsBundleIdentifiers.contains(bundleIdentifier)
                    && Self.hasVisibleSettingsWindow(for: frontmostApplication)

                if stillInSystemSettings {
                    hasObservedSystemSettings = true
                    continue
                }

                if requireInitialSettingsAppearance,
                   !hasObservedSystemSettings,
                   Date().timeIntervalSince(startTime) < 12 {
                    continue
                }

                self.pendingReturnFromSystemSettings = false
                self.systemSettingsMonitorTask = nil
                AppState.shared.handleReturnFromSystemSettingsForPermissionGuide()
                break
            }
        }
    }

    private static func hasVisibleSettingsWindow(for application: NSRunningApplication?) -> Bool {
        guard let application else { return false }
        let windowInfoList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

        return windowInfoList.contains { info in
            let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t
                ?? (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
            let layer = info[kCGWindowLayer as String] as? Int
                ?? (info[kCGWindowLayer as String] as? NSNumber)?.intValue
            let alpha = info[kCGWindowAlpha as String] as? Double
                ?? (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue
                ?? 1

            guard ownerPID == application.processIdentifier, layer == 0, alpha > 0.01 else {
                return false
            }

            if let bounds = info[kCGWindowBounds as String] as? [String: Any],
               let width = bounds["Width"] as? CGFloat,
               let height = bounds["Height"] as? CGFloat {
                return width > 40 && height > 40
            }

            return true
        }
    }
}
