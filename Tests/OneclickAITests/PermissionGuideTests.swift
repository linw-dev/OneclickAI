import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test(arguments: [false, true])
func firstLaunchOffersAccessOnlyOnce(settingsRequested: Bool) {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    func launch(requested: Bool) -> AppState.LaunchPresentation {
        AppState.launchPresentation(
            store: UserDefaultsStore(defaults: fixture.defaults), settingsRequested: requested,
            hasShortcuts: false, needsPermissionGuide: true
        )
    }

    #expect(launch(requested: settingsRequested) == .settings(offerAccessibility: true))
    // Skipping, closing the window and declining a system prompt all leave access off.
    #expect(launch(requested: false) == .menuBar)
    #expect(launch(requested: true) == .settings(offerAccessibility: false))
    #expect(fixture.backend.accessCount == 0)
}

@MainActor
@Test func firstLaunchWithAccessAndExistingShortcutSetups() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    func launch(shortcuts: Bool, missing: Bool, force: Bool = false) -> AppState.LaunchPresentation {
        AppState.launchPresentation(store: fixture.store, settingsRequested: force,
                                    hasShortcuts: shortcuts, needsPermissionGuide: missing)
    }

    #expect(launch(shortcuts: false, missing: false) == .settings(offerAccessibility: false))
    #expect(launch(shortcuts: false, missing: true) == .menuBar)
    // Older installations may have shortcuts but no first-open marker.
    fixture.store.removeValue(for: PreferenceKeys.didLaunch)
    #expect(launch(shortcuts: true, missing: true) == .shortcutGuide)
    #expect(launch(shortcuts: true, missing: false) == .menuBar)
    #expect(launch(shortcuts: true, missing: true, force: true) == .settings(offerAccessibility: false))
    #expect(launch(shortcuts: false, missing: true) == .menuBar)
}

@MainActor
@Test func upgradingKeepsTheExistingFirstLaunchDecision() {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    fixture.defaults.set(true, forKey: "oneclickai.didOpenWorkbench")
    let presentation = AppState.launchPresentation(
        store: fixture.store, settingsRequested: false, hasShortcuts: false, needsPermissionGuide: true
    )
    #expect(presentation == .menuBar)
}

@MainActor
private final class PermissionActions {
    var events: [String] = []

    func window() -> NSWindow {
        let guide = FirstLaunchPermissionView(
            request: { self.events.append("request") },
            openSettings: { self.events.append("settings") },
            recheck: { self.events.append("recheck") },
            skip: { self.events.append("skip") }
        )
        return PermissionGuideWindowController.makeWindow(
            content: guide.environment(\.accessibilityEnabled, true).environment(\.controlActiveState, .key)
        )
    }
}

// Interact with the real controls in an offscreen window. No events go to macOS,
// and none of these callbacks can request a permission or open System Settings.
@MainActor
@Test(arguments: [false, true])
func firstLaunchButtonsAndEscape(requestAccess: Bool) async throws {
    let actions = PermissionActions()
    let window = actions.window()
    defer { window.close() }
    let host = try #require(window.contentView)
    func buttons() -> [AnyObject] {
        host.layoutSubtreeIfNeeded()
        return (host.accessibilityChildren() ?? []).map { $0 as AnyObject }.filter { $0.accessibilityRole?() == .button }
    }
    func press(_ name: String) throws {
        let button = try #require(buttons().first { $0.accessibilityLabel?() == name })
        #expect(button.isAccessibilityEnabled?() == true)
        _ = button.accessibilityPerformPress?()
    }

    let skip = tr("暂时跳过"), request = tr("请求辅助功能权限")
    let settings = tr("打开系统设置"), check = tr("重新检查")
    try await waitForAppState { buttons().count == 2 }
    #expect(Set(buttons().compactMap { $0.accessibilityLabel?() }) == [skip, request])
    #expect(!window.isVisible && !window.isRestorable && window.styleMask.contains(.closable))
    #expect(actions.events.isEmpty)
    if requestAccess {
        try press(request)
        try await waitForAppState { buttons().count == 3 }
        #expect(actions.events == ["request"])
        #expect(Set(buttons().compactMap { $0.accessibilityLabel?() }) == [skip, settings, check])
        try press(settings)
        try press(check)
        try await waitForAppState { actions.events.count == 3 }
        #expect(actions.events == ["request", "settings", "recheck"])
        try press(skip)
    } else {
        let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                      windowNumber: window.windowNumber, context: nil, characters: "\u{1b}",
                                      charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)
        let event = try #require(escape)
        #expect(window.performKeyEquivalent(with: event))
    }
    try await waitForAppState { actions.events.last == "skip" }
    #expect(actions.events == (requestAccess ? ["request", "settings", "recheck", "skip"] : ["skip"]))
    #expect(!window.isVisible)
}

@Test func firstLaunchButtonTranslations() {
    let en = InterfaceLanguage.english.bundle
    let zh = InterfaceLanguage.simplifiedChinese.bundle
    #expect(String(localized: "暂时跳过", bundle: en) == "Skip for now")
    #expect(String(localized: "请求辅助功能权限", bundle: en) == "Request Accessibility")
    #expect(String(localized: "暂时跳过", bundle: zh) == "暂时跳过")
    #expect(String(localized: "请求辅助功能权限", bundle: zh) == "请求辅助功能权限")
}
