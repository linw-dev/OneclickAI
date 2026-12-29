import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        TabView(selection: $appState.selectedSettingsTab) {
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
