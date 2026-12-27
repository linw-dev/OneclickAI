import SwiftUI

struct SettingsView: View {
    let workbench: WorkbenchModel
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var managedApplicationsStore: ManagedApplicationsStore
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @EnvironmentObject private var historyStore: HistoryStore
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @EnvironmentObject private var autoSelectionManager: AutoSelectionManager
    @EnvironmentObject private var resultHandlingManager: ResultHandlingManager
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager

    // Tab clicks and keyboard navigation must respect the same active editor as menu commands.
    static func tabSelection(_ selected: Binding<SettingsTab>, workbench: WorkbenchModel,
                             hasSheet: @escaping () -> Bool, onBusy: @escaping () -> Void) -> Binding<SettingsTab> {
        Binding(get: { selected.wrappedValue }, set: { next in
            let current = selected.wrappedValue
            guard current != next else { return }
            let sheet = hasSheet()
            let leaving = current == .workbench ? workbench : nil
            if SettingsWindowController.canNavigate(hasSheet: sheet, leaving: leaving) {
                selected.wrappedValue = next
            } else {
                // NSTabView has already selected the other item. Republish the
                // current tab so AppKit and SwiftUI display the same selection.
                selected.wrappedValue = current
                if !sheet && !workbench.waitingForComposition { onBusy() }
            }
        })
    }

    private var selectedTab: Binding<SettingsTab> {
        Self.tabSelection($appState.selectedSettingsTab, workbench: workbench,
                          hasSheet: { SettingsWindowController.shared.hasAttachedSheet }) {
            if !appState.isProcessing { appState.reportBusyWorkbench() }
        }
    }

    var body: some View {
        TabView(selection: selectedTab) {
            WorkbenchView(model: workbench)
                .tabItem { Label(tr("工作台"), systemImage: "rectangle.split.2x1") }
                .tag(SettingsTab.workbench)

            GeneralSettingsTab()
                .tabItem { Label(tr("通用"), systemImage: "gearshape") }
                .tag(SettingsTab.general)

            ServiceSettingsTab()
                .tabItem { Label(tr("供应商"), systemImage: "network") }
                .tag(SettingsTab.services)

            AgentManagementTab()
                .tabItem { Label("Agent", systemImage: "brain") }
                .tag(SettingsTab.agents)

            CustomWorkflowSettingsTab()
                .tabItem { Label(tr("工作流"), systemImage: "point.3.connected.trianglepath.dotted") }
                .tag(SettingsTab.workflows)

            ApplicationsSettingsTab()
                .tabItem { Label(tr("应用"), systemImage: "app.connected.to.app.below.fill") }
                .tag(SettingsTab.applications)

            HistorySettingsTab()
                .tabItem { Label(tr("历史记录"), systemImage: "clock.arrow.circlepath") }
                .tag(SettingsTab.history)
        }
        .padding(18)
    }
}
