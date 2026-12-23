import SwiftUI

@main
struct OneclickAIApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("文本工作台") { AppState.shared.openSettings(.workbench) }
                    .keyboardShortcut("1", modifiers: [.command])
                Button("设置…") { AppState.shared.openSettings(.general) }
                    .keyboardShortcut(",", modifiers: [.command])
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        StatusBarController.shared.setup()
        AppState.shared.bootstrap()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        AppState.shared.refreshPermissionStatus(reloadHotkeyRegistration: false)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { AppState.shared.openSettings(.workbench) }
        return true
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        false
    }
}
