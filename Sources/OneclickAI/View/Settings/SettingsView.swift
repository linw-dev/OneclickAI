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

    var body: some View {
        TabView(selection: $appState.selectedSettingsTab) {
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
