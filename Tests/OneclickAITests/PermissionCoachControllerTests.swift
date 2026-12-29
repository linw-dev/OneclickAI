import AppKit
import Testing
@testable import OneclickAI

@MainActor
@Test func permissionCoachUsesOnlyTheSettingsWindowOnTheCorrectDisplay() throws {
    func row(_ pid: pid_t, layer: Int = 0, visible: Bool = true, width: CGFloat = 740) -> [String: Any] {
        let frame = CGRect(x: -1100, y: -200, width: width, height: 600)
        return [
            kCGWindowOwnerPID as String: NSNumber(value: pid),
            kCGWindowLayer as String: NSNumber(value: layer),
            kCGWindowNumber as String: NSNumber(value: 42),
            kCGWindowIsOnscreen as String: visible,
            kCGWindowBounds as String: frame.dictionaryRepresentation
        ]
    }
    let other = [row(11), row(12, layer: 1), row(12, visible: false), row(12, width: 250)]
    #expect(PermissionCoachController.settingsBounds(in: other, pid: 12, primaryHeight: 900) == nil)
    let match = try #require(PermissionCoachController.settingsBounds(
        in: other + [row(12)], pid: 12, primaryHeight: 900
    ))
    #expect(match.id == 42)
    #expect(match.frame == CGRect(x: -1100, y: 500, width: 740, height: 600))
}

@MainActor
@Test func permissionCoachChoosesClearSpaceAndClampsToVisibleDisplay() {
    let size = CGSize(width: 300, height: 340)
    func place(_ settings: CGRect?, _ display: CGRect) -> CGRect {
        PermissionCoachController.placement(size: size, beside: settings, in: display)
    }
    let display = CGRect(x: -1350, y: 78, width: 1280, height: 830)
    let left = CGRect(x: -1350, y: 340, width: 760, height: 650)
    let right = CGRect(x: -852, y: -180, width: 760, height: 650)
    #expect(place(left, display).minX > left.maxX)
    #expect(place(right, display).maxX < right.minX)
    let narrow = CGRect(x: 20, y: 58, width: 890, height: 1200)
    let top = CGRect(x: 44, y: 630, width: 780, height: 580)
    let bottom = CGRect(x: 44, y: 90, width: 780, height: 580)
    #expect(place(top, narrow).maxY < top.minY)
    #expect(place(bottom, narrow).minY > bottom.maxY)
    for anchor in [left, right, display, nil] {
        let panel = place(anchor, display)
        #expect(display.contains(panel))
        #expect(panel.size == size)
    }
    #expect(place(display, display).maxX < display.midX)
}

@MainActor
@Test(arguments: [PermissionCoachKind.accessibility(modern: true), .inputMonitoring], [false, true])
func permissionCoachPanelNeverTakesFocus(kind: PermissionCoachKind, granted: Bool) {
    let panel = PermissionCoachController.makePanel(kind: kind, granted: granted) {}
    defer { panel.close() }
    #expect(panel.styleMask.contains(.nonactivatingPanel))
    #expect(!panel.canBecomeMain && !panel.canBecomeKey)
    #expect(!panel.hidesOnDeactivate && !panel.isRestorable)
    #expect(panel.level == .floating && panel.isMovableByWindowBackground)
    #expect(panel.contentView?.acceptsFirstMouse(for: nil) == true)
    #expect(panel.frame.width == 300 && panel.frame.height > 40)
    #expect(!panel.isVisible)
}

@MainActor
@Test func stoppedCoachReleasesPendingChecksWithoutInspectingOtherApps() async throws {
    let controller = PermissionCoachController()
    weak var retained: NSObject?
    var invoked = false
    do {
        let sentinel = NSObject()
        retained = sentinel
        controller.start(kind: .accessibility(modern: false), isGranted: { _ = sentinel; invoked = true; return false },
                         onGranted: { invoked = true })
        controller.start(kind: .accessibility(modern: true), isGranted: { invoked = true; return true }, onGranted: { invoked = true })
        controller.stop()
    }
    try await waitForAppState { retained == nil }
    #expect(!invoked)
}

// Model a delayed grant after leaving System Settings, including one
// transient positive read. No real app activation or system permissions.
@MainActor
@Test(arguments: [PermissionCoachKind.accessibility(modern: false), .inputMonitoring])
func coachWaitsForStableGrantAfterLeavingSettings(kind: PermissionCoachKind) async throws {
    let controller = PermissionCoachController()
    defer { controller.stop() }
    let readings = [false, true, false, false, true, true]
    var samples = 0
    var completions = 0
    controller.start(kind: kind, isGranted: {
        defer { samples += 1 }
        return readings[min(samples, readings.count - 1)]
    }, onGranted: {
        completions += 1
        #expect(samples == readings.count)
        // Closing the original guide also dismisses its coach.
        controller.stop()
    }, settingsInFront: { nil }, interval: .milliseconds(5))
    try await waitForAppState { completions > 0 }
    #expect(completions == 1)
    #expect(samples == readings.count)
}

@MainActor
@Test func coachDismissalCancelsUnconfirmedGrant() async throws {
    let controller = PermissionCoachController()
    defer { controller.stop() }
    var samples = 0
    var granted = false
    controller.start(kind: .accessibility(modern: true), isGranted: {
        samples += 1
        controller.stop()
        return true
    }, onGranted: { granted = true }, settingsInFront: { nil }, interval: .milliseconds(5))
    try await waitForAppState { samples > 0 }
    #expect(samples == 1)
    #expect(!granted)
}

@MainActor
@Test func inputMonitoringUsesTheSameCoachFromEitherButtonWithoutRepeatingPrompts() {
    var status = InputMonitoringPermissionStatus.unknown
    var grantImmediately = false
    var events: [String] = []
    let helper = InputMonitoringPermissionHelper(check: { status }, request: {
        events.append("request")
        if grantImmediately { status = .granted }
    }, open: { events.append("settings") })

    func run(_ action: InputMonitoringPermissionHelper.Action) -> [String] {
        events = []
        let resolved = helper.begin(action) { events.append("coach") }
        #expect(resolved == status)
        return events
    }

    #expect(run(.openSettings) == ["coach", "settings"])
    #expect(run(.request) == ["request", "coach", "settings"])
    status = .denied
    #expect(run(.request) == ["coach", "settings"])
    status = .unknown
    grantImmediately = true
    #expect(run(.request) == ["request"])
    #expect(status == .granted)
    #expect(run(.request).isEmpty)
    #expect(run(.openSettings) == ["settings"])
}

@MainActor
@Test func switchingToInputMonitoringCancelsAccessibilityChecks() async throws {
    let controller = PermissionCoachController()
    defer { controller.stop() }
    var completions: [String] = []
    controller.start(kind: .accessibility(modern: true), isGranted: { true },
                     onGranted: { completions.append("accessibility") }, settingsInFront: { nil })
    controller.start(kind: .inputMonitoring, isGranted: { true },
                     onGranted: { completions.append("input") }, settingsInFront: { nil }, interval: .milliseconds(5))
    try await waitForAppState { !completions.isEmpty }
    #expect(completions == ["input"])
}
