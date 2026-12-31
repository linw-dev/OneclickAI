import SwiftUI

/// The real menu views receive a fictional command catalog. All interactions
/// stay inside the preview, including quit, history, manual input and HTTP.
struct MenuBarLivePreview: View {
    enum Scene { case click, details }

    @AppStorage(PreferenceKeys.statusMenuTrendRange) private var range = StatusMenuTrendRange.days7
    @AppStorage(PreferenceKeys.statusMenuTrendMetric) private var metric = StatusMenuTrendMetric.invocations
    @AppStorage(PreferenceKeys.statusMenuChartStyle) private var style = StatusMenuChartStyle.line
    @ViewState private var scene: Scene
    @ViewState private var notice: String?
    private let catalog = MenuPreviewSamples.catalog

    init(initialScene: Scene = .click) {
        _scene = ViewState(initialValue: initialScene)
    }

    var body: some View {
        VStack(spacing: 8) {
            LivePreviewTabs(selection: $scene, items: [(Scene.click, tr("单击")), (Scene.details, tr("右键"))])
            GeometryReader { area in
                // In a short window keep the native text readable and scroll
                // the rows, rather than scaling five actions down to half size.
                let rows = area.size.height < 285 ? 3 : area.size.height < 340 ? 4 : 6
                let size = panelSize(maximumRows: rows)
                let scale = max(0.1, min(1, (area.size.width - 24) / size.width, (area.size.height - 12) / size.height))
                panel(maximumRows: rows)
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(scale)
                    .frame(width: area.size.width, height: area.size.height)
            }
            .overlay(alignment: .bottom) {
                if let notice {
                    Text(verbatim: notice)
                        .font(.callout.weight(.medium))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal, 12).allowsHitTesting(false)
                }
            }
        }
        .onChange(of: range) { _ in scene = .details }
        .onChange(of: metric) { _ in scene = .details }
        .onChange(of: style) { _ in scene = .details }
        .onChange(of: scene) { _ in notice = nil }
        .task(id: notice) {
            guard notice != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { notice = nil }
        }
    }

    private func panelSize(maximumRows: Int) -> CGSize {
        switch scene {
        case .click: StatusSearchView.size(for: catalog, maximumRows: maximumRows)
        case .details: CGSize(width: 356, height: 342)
        }
    }

    @ViewBuilder private func panel(maximumRows: Int) -> some View {
        switch scene {
        case .click:
            MenuListExample(catalog: catalog, application: "TextEdit", mode: tr("仅预览"),
                            maximumRows: maximumRows, activate: select)
                .shadow(color: .black.opacity(0.16), radius: 12, y: 5)
        case .details:
            MenuTrendExample(range: range, metric: metric, style: style)
        }
    }

    private func select(_ id: StatusCommand.ID) {
        switch id {
        case .details, .history: scene = .details
        case .agent(let agent):
            notice = SettingsPreviewExample(agentID: agent, mode: .showFloatingPanel).output
        default:
            let title = catalog.commands.first { $0.id == id }?.title ?? tr("菜单栏")
            notice = title + " · " + tr("预览中不会执行此操作")
        }
    }
}

private struct MenuTrendExample: View {
    let range: StatusMenuTrendRange
    let metric: StatusMenuTrendMetric
    let style: StatusMenuChartStyle
    @AppStorage(PreferenceKeys.showAgentIcons) private var showAgentIcons = true
    @StateObject private var snapshots = Snapshots()

    /// Changing the metric or appearance only redraws the chart.
    private final class Snapshots: ObservableObject {
        private let now = Date()
        lazy var week = MenuPreviewSamples.statistics(for: .days7, now: now)
        lazy var month = MenuPreviewSamples.statistics(for: .days30, now: now)
    }

    var body: some View {
        let statistics = range == .days7 ? snapshots.week : snapshots.month
        let peak = statistics.days.map { $0.counts[metric] }.max() ?? 0
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 22, height: 22)
                Text("OneclickAI").font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(tr("示例数据")).foregroundStyle(.secondary)
            }
            Divider()
            Text(tr("常用操作")).font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                ForEach(MenuPreviewSamples.catalog.visibleActions.filter(\.isAgent)) { command in
                    HStack(spacing: 6) {
                        if showAgentIcons { ActionMark(symbol: command.symbol, size: 22) }
                        Text(verbatim: command.title).lineLimit(1)
                        Spacer(minLength: 2)
                        Text(verbatim: "\(statistics.total.byAgent[command.title, default: 0])")
                            .monospacedDigit().foregroundStyle(.secondary)
                    }
                    .frame(height: 22)
                    .accessibilityElement(children: .combine)
                }
            }
            Divider()
            HStack {
                Text(tr("历史趋势")).font(.headline)
                Spacer()
                Text(verbatim: "\(range.shortTitle) · \(metric.title) · \(style.title)").foregroundStyle(.secondary)
            }
            StatusTrendChart(statistics: statistics, metric: metric, style: style)
                .frame(height: 100)
            HStack {
                Text(tr("总计 \(statistics.total[metric])")).fontWeight(.medium)
                Spacer()
                Text(tr("单日峰值 \(peak)")).foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 12))
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.settingsSurface, in: shape)
        .overlay(shape.strokeBorder(Color.settingsLine))
        .shadow(color: .black.opacity(0.16), radius: 12, y: 5)
    }
}
