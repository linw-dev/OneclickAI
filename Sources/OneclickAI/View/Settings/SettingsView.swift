import SwiftUI

extension SettingsTab {
    var title: String {
        switch self {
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
        case .general: "gearshape"
        case .services: "server.rack"
        case .agents: "sparkle"
        case .workflows: "square.3.layers.3d"
        case .applications: "square.grid.2x2"
        case .history: "clock.arrow.circlepath"
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                SettingsNavigation()
                    .frame(width: proxy.size.width < 940 ? 178 : 202)
                    .background(.thinMaterial)
                    .background(Color.teal.opacity(scheme == .dark ? 0.05 : 0.08))
                Divider()
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            .background(scheme == .dark
                        ? Color(red: 0.047, green: 0.082, blue: 0.125)
                        : Color(nsColor: .textBackgroundColor))
        }
    }

    @ViewBuilder private var detail: some View {
        switch appState.selectedSettingsTab {
        case .general: GeneralSettingsTab()
        case .services: ServiceSettingsTab()
        case .agents: AgentManagementTab()
        case .workflows: CustomWorkflowSettingsTab()
        case .applications: ApplicationsSettingsTab()
        case .history: HistorySettingsTab().padding(14)
        }
    }
}

private struct SettingsNavigation: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.colorScheme) private var scheme
    @ViewState private var searching = false
    @ViewState private var hovered: SettingsTab?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 39, height: 39)
                Text("OneclickAI").font(.system(size: 19, weight: .bold))
            }
            .padding(.leading, 6)
            .padding(.vertical, 18)

            Button { searching = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                    ViewThatFits(in: .horizontal) {
                        Text(tr("搜索设置")).fixedSize()
                        Text(tr("搜索")).fixedSize()
                    }
                    Spacer(minLength: 0)
                    Text("⌘K").font(.callout)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary.opacity(0.28)))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("k", modifiers: .command)
            .accessibilityLabel(tr("搜索设置"))
            .popover(isPresented: $searching, arrowEdge: .trailing) {
                SettingsSearch { searching = false }
            }
            .padding(.bottom, 14)

            ForEach(SettingsTab.allCases) { tab in
                let active = tab == appState.selectedSettingsTab
                Button {
                    if !active { appState.selectedSettingsTab = tab }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: tab.symbol).font(.system(size: 17)).frame(width: 22)
                            .foregroundStyle(active ? accent : .primary)
                        Text(tab.title).font(.system(size: 16, weight: active ? .semibold : .regular))
                    }
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                    .background(active ? accent.opacity(0.15) : .primary.opacity(hovered == tab ? 0.055 : 0),
                                in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(active ? 0.24 : 0)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .onHover { inside in
                    if inside { hovered = tab } else if hovered == tab { hovered = nil }
                }
                .padding(.bottom, 3)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
    }

    private var accent: Color {
        scheme == .dark ? Color(red: 0.30, green: 0.93, blue: 0.83) : Color(red: 0, green: 0.45, blue: 0.51)
    }
}
