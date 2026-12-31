import AppKit
import SwiftUI

extension SettingsTab {
    var title: String {
        switch self {
        case .actions: tr("动作库")
        case .general: tr("通用")
        case .services: tr("供应商")
        case .agents: "Agent"
        case .workflows: tr("工作流")
        case .applications: tr("应用")
        case .history: tr("历史记录")
        }
    }

    var symbol: String {
        switch self {
        case .actions: "bolt.fill"
        case .general: "gearshape"
        case .services: "server.rack"
        case .agents: "sparkles"
        case .workflows: "square.3.layers.3d"
        case .applications: "square.grid.2x2"
        case .history: "clock.arrow.circlepath"
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    var body: some View {
        SettingsShell { detail }
    }

    @ViewBuilder private var detail: some View {
        switch appState.selectedSettingsTab {
        case .actions: ActionLibraryView()
        case .general: GeneralSettingsTab()
        case .services: ServiceSettingsTab()
        case .agents: AgentManagementTab()
        case .workflows: CustomWorkflowSettingsTab()
        case .applications: ApplicationsSettingsTab()
        case .history: HistorySettingsTab()
        }
    }
}

struct SettingsShell<Content: View>: View {
    @ViewBuilder let detail: () -> Content
    @ViewState private var collapsed = false

    var body: some View {
        GeometryReader { proxy in
            let width = min(228, max(168, (proxy.size.width - 870) * 0.11 + 168)).rounded()
            HStack(spacing: 0) {
                SettingsNavigation(collapsed: $collapsed, compact: proxy.size.height < 640)
                    .frame(width: collapsed ? 64 : width)
                detail()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color.settingsCanvas)
            .tint(Color.settingsAccent)
        }
    }
}

private struct SettingsNavigation: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Binding var collapsed: Bool
    let compact: Bool
    @ViewState private var searching = false
    @ViewState private var hovered: SettingsTab?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                if !collapsed { brand }
                sidebarToggle
            }
            .frame(maxWidth: .infinity)
            .frame(height: collapsed ? 38 : 64)
            search.padding(.bottom, compact ? 12 : 17)
            ForEach([SettingsTab.actions, .applications, .services, .history, .general]) { tab in
                navigationButton(tab)
                    .padding(.bottom, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, collapsed ? 10 : 11)
        .padding(.bottom, compact ? 8 : 12)
        .background {
            if reduceTransparency || contrast == .increased {
                Color.settingsSidebar
            } else {
                Rectangle().fill(.regularMaterial).overlay(Color.settingsSidebar.opacity(0.77))
            }
        }
        .overlay(alignment: .trailing) {
            Color.settingsLine.frame(width: contrast == .increased ? 1.5 : 0.8)
        }
    }

    private var sidebarToggle: some View {
        let hint = collapsed ? tr("展开侧边栏") : tr("收起侧边栏")
        return Button { collapsed.toggle() } label: {
            Image(systemName: "sidebar.left")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.settingsMuted)
                .frame(width: 26, height: 29)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("s", modifiers: [.control, .command])
        .accessibilityLabel(hint)
        .help(hint + " (⌃⌘S)")
    }

    private var search: some View {
        Button { searching = true } label: {
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                if !collapsed {
                    ViewThatFits(in: .horizontal) {
                        Text(tr("搜索设置")).fixedSize()
                        Text(tr("搜索")).fixedSize()
                    }
                    Spacer(minLength: 0)
                    Text("⌘K").font(.system(size: 11, weight: .medium))
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(Color.settingsMuted)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: SettingsFieldMetrics.searchHeight)
            .background(Color.settingsSurface.opacity(0.82), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.09)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("k", modifiers: .command)
        .accessibilityLabel(tr("搜索设置"))
        .help(tr("搜索设置") + " (⌘K)")
        .popover(isPresented: $searching, arrowEdge: .trailing) {
            SettingsSearch { searching = false }
        }
    }

    private var brand: some View {
        HStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage).resizable()
                .frame(width: 32, height: 32).accessibilityHidden(true)
            Text("OneclickAI").font(.system(size: compact ? 15 : 17, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.82)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func navigationButton(_ tab: SettingsTab) -> some View {
        let active = tab == appState.selectedSettingsTab || (tab == .actions && [.agents, .workflows].contains(appState.selectedSettingsTab))
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Button {
            if tab == .services { appState.selectedProviderSettingsID = nil }
            if tab == .applications { appState.selectedApplicationSettingsBundleIdentifier = nil }
            appState.selectedSettingsTab = tab
        } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 15, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? Color.settingsAccent : Color.settingsMuted)
                    .frame(width: 21, height: 23)
                    .accessibilityHidden(true)
                if !collapsed {
                    Text(tab.title)
                        .font(.system(size: compact ? 14 : 15, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? Color.settingsAccent : .primary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: compact ? 32 : 37,
                   alignment: collapsed ? .center : .leading)
            .background(active ? Color.settingsSelection : .primary.opacity(hovered == tab ? 0.07 : 0), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(active ? .isSelected : [])
        .onHover { inside in
            if inside { hovered = tab } else if hovered == tab { hovered = nil }
        }
        .help(tab.title)
    }
}
