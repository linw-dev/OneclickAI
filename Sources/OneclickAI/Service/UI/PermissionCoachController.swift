import AppKit
import SwiftUI

/// A short-lived companion to System Settings. Never activate OneclickAI, send
/// input to Settings, or infer authorization from a drag or a window change.
@MainActor
final class PermissionCoachController: NSObject {
    private var tracking: Task<Void, Never>?
    private var panel: NSPanel?
    private var settingsWindow: CGWindowID?
    private var lookupAttempts = 0
    private var lastPlacement: CGRect?

    private func observeActivation() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appChanged(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
    }

    func start(
        kind: PermissionCoachKind, isGranted: @escaping @MainActor () -> Bool,
        onGranted: @escaping @MainActor () -> Void,
        settingsInFront: @escaping @MainActor () -> pid_t? = { PermissionCoachController.settingsPID },
        interval: Duration = .milliseconds(450)
    ) {
        stop()
        observeActivation()
        tracking = Task { [weak self] in
            let deadline = ContinuousClock.now + .seconds(120)
            var previouslyGranted = false
            while !Task.isCancelled, self != nil, ContinuousClock.now < deadline {
                // A system sheet or a fast switch back to settings can take
                // focus before macOS publishes the new grant. Only UI needs focus.
                let granted = isGranted()
                guard !Task.isCancelled else { return }
                if granted && previouslyGranted {
                    guard let self else { return }
                    let wasVisible = self.panel?.isVisible == true
                    self.stop()
                    onGranted()
                    // Closing the guide also stops tracking. Show the checkmark
                    // only after publishing the result, so dismissing it is safe.
                    if wasVisible, self.tracking == nil, let pid = settingsInFront() {
                        self.observeActivation()
                        self.show(kind: kind, granted: true, pid: pid)
                        self.tracking = Task { [weak self] in
                            try? await Task.sleep(for: .seconds(1))
                            if !Task.isCancelled { self?.stop() }
                        }
                    }
                    return
                }
                previouslyGranted = granted
                if let pid = settingsInFront() {
                    self?.show(kind: kind, granted: false, pid: pid)
                } else {
                    self?.hide()
                }
                try? await Task.sleep(for: interval)
            }
            if !Task.isCancelled { self?.stop() }
        }
    }

    func stop() {
        tracking?.cancel()
        tracking = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        hide()
        panel?.close()
        panel = nil
        lastPlacement = nil
    }

    private static var settingsPID: pid_t? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == "com.apple.systempreferences" else { return nil }
        return app.processIdentifier
    }

    @objc nonisolated private func appChanged(_ notification: Notification) {
        // Hide immediately on app switches, including “Show in Finder”.
        Task { @MainActor [weak self] in
            if Self.settingsPID == nil { self?.hide() }
        }
    }

    private func hide() {
        if panel?.isVisible == true { panel?.orderOut(nil) }
        settingsWindow = nil
        lookupAttempts = 0
    }

    private func show(kind: PermissionCoachKind, granted: Bool, pid: pid_t) {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return }
        let anchor = settingsFrame(pid: pid, primaryHeight: primary.frame.height)
        // Give Settings time to create its window before using a fallback position.
        if anchor == nil && lookupAttempts < 3 && !granted { return }
        if panel == nil || granted {
            panel?.close()
            panel = Self.makePanel(kind: kind, granted: granted) { [weak self] in self?.stop() }
            lastPlacement = nil
        }
        guard let panel else { return }
        let screen = anchor.flatMap { rect in
            screens.max { $0.frame.overlap(rect) < $1.frame.overlap(rect) }
        } ?? NSScreen.main ?? primary
        let frame = Self.placement(size: panel.frame.size, beside: anchor, in: screen.visibleFrame)
        // Let the user move the card aside until the Settings window moves.
        if lastPlacement != frame {
            panel.setFrame(frame, display: true)
            lastPlacement = frame
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    // Resolve the Settings window once per activation, then ask only for that
    // window's geometry. No window titles, screenshots, or AX access required.
    private func settingsFrame(pid: pid_t, primaryHeight: CGFloat) -> CGRect? {
        let options: CGWindowListOption
        if settingsWindow == nil {
            guard lookupAttempts < 3 else { return nil }
            lookupAttempts += 1
            options = [.optionOnScreenOnly, .excludeDesktopElements]
        } else {
            options = .optionIncludingWindow
        }
        let rows = CGWindowListCopyWindowInfo(options, settingsWindow ?? kCGNullWindowID) as? [[String: Any]]
        let match = Self.settingsBounds(in: rows ?? [], pid: pid, primaryHeight: primaryHeight)
        if settingsWindow != nil && match == nil {
            lookupAttempts = 0
            panel?.orderOut(nil)
        }
        settingsWindow = match?.id
        return match?.frame
    }

    static func settingsBounds(
        in rows: [[String: Any]], pid: pid_t, primaryHeight: CGFloat
    ) -> (id: CGWindowID, frame: CGRect)? {
        for row in rows {
            guard row[kCGWindowOwnerPID as String] as? pid_t == pid,
                  row[kCGWindowLayer as String] as? Int == 0,
                  row[kCGWindowIsOnscreen as String] as? Bool == true,
                  let id = row[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 500, rect.height >= 300 else { continue }
            // Quartz's origin is the top left of the primary display, AppKit's is bottom left.
            return (id, CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height))
        }
        return nil
    }

    static func placement(size: CGSize, beside anchor: CGRect?, in screen: CGRect) -> CGRect {
        let margin: CGFloat = 12
        let visible = screen.insetBy(dx: margin, dy: margin)
        let bounds = anchor ?? visible
        let right = bounds.maxX + margin
        let left = bounds.minX - size.width - margin
        var x = visible.minX
        var y = bounds.maxY - size.height - 40
        if right + size.width <= visible.maxX {
            x = right
        } else if left >= visible.minX {
            x = left
        } else if bounds.minY - margin - size.height >= visible.minY {
            y = bounds.minY - margin - size.height
        } else if bounds.maxY + margin + size.height <= visible.maxY {
            y = bounds.maxY + margin
        }
        // With no free side, cover the sidebar rather than the permission switches.
        y = max(visible.minY, min(y, visible.maxY - size.height))
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    static func makePanel(kind: PermissionCoachKind, granted: Bool, dismiss: @escaping () -> Void) -> NSPanel {
        let host = CoachHost(rootView: PermissionCoachView(kind: kind, granted: granted, dismiss: dismiss))
        let panel = CoachPanel(
            contentRect: NSRect(origin: .zero, size: host.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.title = tr("OneclickAI 权限引导")
        panel.isRestorable = false
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.contentView = host
        return panel
    }
}

private extension CGRect {
    func overlap(_ rect: CGRect) -> CGFloat {
        let common = intersection(rect)
        return common.width * common.height
    }
}

private final class CoachPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class CoachHost: NSHostingView<PermissionCoachView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
