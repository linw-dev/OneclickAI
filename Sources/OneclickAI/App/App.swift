import SwiftUI

@main
enum OneclickAIApp {
    @MainActor static func main() {
        if #available(macOS 15, *) {
            MenuBarApp.main()
        } else {
            LegacyMenuBarApp.main()
        }
    }
}

// AppKit owns the actual windows. Suppress the empty Settings scene used for
// menu commands, or SwiftUI can open a blank window behind the app’s settings.
@available(macOS 15, *)
private struct MenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        AppCommandsScene()
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
    }
}

// SceneBuilder has no if/else for the pre-macOS 15 launch behavior.
private struct LegacyMenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    var body: some Scene { AppCommandsScene() }
}

private struct AppCommandsScene: Scene {
    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(tr("设置…")) { AppState.shared.openSettings(AppState.landingTab) }
                    .keyboardShortcut(",", modifiers: [.command])
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        StatusBarController.shared.setup()
        AppState.shared.bootstrap()
        SoftwareUpdates.shared.start()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        AppState.shared.refreshPermissionsOnActivation()
    }

    func applicationDidHide(_ notification: Notification) {
        HotkeyManager.shared.syncResultFocusRegistration()
    }

    func applicationDidUnhide(_ notification: Notification) {
        HotkeyManager.shared.syncResultFocusRegistration()
    }

    func applicationWillTerminate(_ notification: Notification) {
        HistoryStore.shared.flushPendingWrites()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { AppState.shared.openSettings(AppState.landingTab) }
        return true
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        false
    }
}
