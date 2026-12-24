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
                Button(tr("文本工作台")) { AppState.shared.openSettings(.workbench) }
                    .keyboardShortcut("1", modifiers: [.command])
                Button(tr("对比草稿")) { AppState.shared.openWorkbench(.compare) }
                    .keyboardShortcut("2", modifiers: [.command])
                Button(tr("设置…")) { AppState.shared.openSettings(.general) }
                    .keyboardShortcut(",", modifiers: [.command])
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let selectionService = SelectionService { text in
        AppState.shared.openSettings(.workbench)
        return SettingsWindowController.shared.receiveSelection(text)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if Bundle.main.bundleIdentifier == "com.oneclickai.menubar" {
            NSApp.servicesProvider = selectionService
        }
        StatusBarController.shared.setup()
        AppState.shared.bootstrap()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        AppState.shared.refreshPermissionStatus(reloadHotkeyRegistration: false)
    }

    func applicationWillTerminate(_ notification: Notification) {
        HistoryStore.shared.flushPendingWrites()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { AppState.shared.openSettings(.workbench) }
        return true
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        false
    }
}
