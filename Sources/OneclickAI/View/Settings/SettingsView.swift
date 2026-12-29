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

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                SettingsNavigation()
                    .frame(width: min(206, max(170, (proxy.size.width - 870) * 0.21 + 170)).rounded())
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.settingsCanvas)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.settingsLine).allowsHitTesting(false)
                    }
                    .padding([.bottom, .trailing], 8)
            }
            .background(Color.settingsSidebar)
            .tint(Color.settingsAccent)
        }
    }

    @ViewBuilder private var detail: some View {
        switch appState.selectedSettingsTab {
        case .general: GeneralSettingsTab()
        case .services: ServiceSettingsTab()
        case .agents: AgentManagementTab()
        case .workflows: CustomWorkflowSettingsTab()
        case .applications: ApplicationsSettingsTab()
        case .history: HistorySettingsTab()
        }
    }
}

private struct SettingsNavigation: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewState private var searching = false
    @ViewState private var hovered: SettingsTab?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 35, height: 35)
                    .accessibilityHidden(true)
                Text("OneclickAI").font(.system(size: 17, weight: .bold))
            }
            .padding(.leading, 4)
            .frame(height: 64)

            Button { searching = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                    ViewThatFits(in: .horizontal) {
                        Text(tr("搜索设置")).fixedSize()
                        Text(tr("搜索")).fixedSize()
                    }
                    Spacer(minLength: 0)
                    Text("⌘K").font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                }
                .font(.system(size: 13))
                .foregroundStyle(Color.settingsMuted)
                .padding(.horizontal, 9)
                .frame(height: 32)
                .background(Color.settingsCanvas, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.settingsLine))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("k", modifiers: .command)
            .accessibilityLabel(tr("搜索设置"))
            .popover(isPresented: $searching, arrowEdge: .trailing) {
                SettingsSearch { searching = false }
            }
            .padding(.bottom, 16)

            ForEach(SettingsTab.allCases) { tab in
                let active = tab == appState.selectedSettingsTab
                if tab == .history || tab == .services {
                    Color.primary.opacity(0.09).frame(height: 1)
                        .padding(.horizontal, 9).padding(.vertical, 9)
                }
                Button {
                    if !active { appState.selectedSettingsTab = tab }
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: tab.symbol).font(.system(size: 15, weight: .medium))
                            .frame(width: 19)
                            .foregroundStyle(active ? Color.settingsAccent : .settingsMuted)
                        Text(tab.title).font(.system(size: 14, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? Color.settingsAccent : .primary)
                    }
                    .padding(.horizontal, 11)
                    .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                    .background(active ? Color.settingsSelection : .primary.opacity(hovered == tab ? 0.05 : 0),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(alignment: .leading) {
                        if active { Capsule().fill(Color.settingsAccent).frame(width: 3, height: 16) }
                    }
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
        .padding(.horizontal, 12)
        .background(alignment: .bottom) {
            if !reduceTransparency && contrast == .standard {
                SettingsContours().frame(height: 146)
            }
        }
    }
}

/// A static, low-contrast line study. No timer, blur or image asset.
struct SettingsContours: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var lines = Path()
            for i in 0...22 {
                let t = CGFloat(i) / 22
                lines.move(to: CGPoint(x: -1, y: h * (0.32 + t * 0.54)))
                lines.addCurve(to: CGPoint(x: w + 1, y: h * (0.22 + 0.80 * t)),
                               control1: CGPoint(x: w * 0.36, y: h * (0.16 + 1.15 * t)),
                               control2: CGPoint(x: w * 0.68, y: h * (1.18 - 1.04 * t)))
            }
            context.stroke(lines, with: .linearGradient(
                Gradient(colors: [.settingsAccent.opacity(0.11), .settingsAccent.opacity(0.25),
                                  .settingsAccent.opacity(0.035)]),
                startPoint: .zero, endPoint: CGPoint(x: w, y: h)), lineWidth: 0.7)
        }
        .background(LinearGradient(colors: [.clear, Color.settingsAccent.opacity(0.07)],
                                   startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
