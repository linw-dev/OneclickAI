import Charts
import KeyboardShortcuts
import SwiftUI

struct StatusBarMenu: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var managedApplicationsStore: ManagedApplicationsStore
    @EnvironmentObject private var serviceRegistry: AIServiceRegistry
    @EnvironmentObject private var historyStore: HistoryStore
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @EnvironmentObject private var resultHandlingManager: ResultHandlingManager
    @EnvironmentObject private var workflowManager: CustomWorkflowManager
    let currentApplication: FrontmostApplicationInfo?
    @AppStorage(PreferenceKeys.statusMenuTrendRange) private var trendRangeRawValue = StatusMenuTrendRange.days7.rawValue
    @AppStorage(PreferenceKeys.statusMenuTrendMetric) private var trendMetricRawValue = StatusMenuTrendMetric.invocations.rawValue
    @AppStorage(PreferenceKeys.statusMenuChartStyle) private var chartStyleRawValue = StatusMenuChartStyle.line.rawValue
    @ViewState private var activeHeaderEditor: StatusMenuHeaderEditor?

    private var trendRange: StatusMenuTrendRange {
        get { StatusMenuTrendRange(rawValue: trendRangeRawValue) ?? .days7 }
        nonmutating set { trendRangeRawValue = newValue.rawValue }
    }

    private var trendMetric: StatusMenuTrendMetric {
        get { StatusMenuTrendMetric(rawValue: trendMetricRawValue) ?? .invocations }
        nonmutating set { trendMetricRawValue = newValue.rawValue }
    }

    private var chartStyle: StatusMenuChartStyle {
        get { StatusMenuChartStyle(rawValue: chartStyleRawValue) ?? .line }
        nonmutating set { chartStyleRawValue = newValue.rawValue }
    }

    private var currentManagedPreset: KnownApplicationPreset? {
        guard let app = currentApplication else { return nil }
        return .init(
            displayName: app.displayName,
            bundleIdentifier: app.bundleIdentifier,
            appPath: app.runningApplication?.bundleURL?.path
        )
    }

    private var currentEffectiveAssignments: [AgentShortcutAssignment] {
        guard let preset = currentManagedPreset else { return [] }
        var seenAgentIDs = Set<UUID>()
        return hotkeyManager
            .effectiveAgentShortcuts(for: preset)
            .filter { seenAgentIDs.insert($0.agentID).inserted }
    }

    private var menuAgent: AIAgent? {
        let agents = agentManager.agents
        guard let preset = currentManagedPreset else { return agents.first }
        if let id = hotkeyManager.preferredAgentID(for: preset),
           let selected = agents.first(where: { $0.id == id }) { return selected }
        if let latest = historyStore.items.first(where: { $0.bundleIdentifier == preset.bundleIdentifier }),
           let recent = agents.first(where: { $0.name == latest.agentName }) { return recent }
        let firstID = currentEffectiveAssignments.first?.agentID
        return agents.first(where: { $0.id == firstID }) ?? agents.first
    }

    private var displayedAgentAssignment: AgentShortcutAssignment? {
        guard let id = menuAgent?.id else { return nil }
        return currentEffectiveAssignments.first(where: { $0.agentID == id })
    }

    private var displayedShortcutValue: String {
        guard let assignment = displayedAgentAssignment else { return tr("未配置") }
        return hotkeyManager.shortcutDescription(for: assignment)
    }

    private var menuHeight: CGFloat {
        let preferred: CGFloat = historyStore.items.isEmpty ? 390 : 712
        return min(preferred, (NSScreen.main?.visibleFrame.height ?? 750) - 42)
    }

    private func agentSummaryColumns(_ counts: HistoryStatistics.Counts) -> [[StatusMenuAgentSummary]] {
        let ranked = counts.byAgent.sorted {
            if $0.value == $1.value {
                return $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending
            }
            return $0.value > $1.value
        }
        let summaries = ranked.prefix(4).map { name, count in
            let agent = agentManager.agents.first(where: { $0.name == name })
            return StatusMenuAgentSummary(
                name: name,
                count: count,
                iconText: agent?.resolvedIconText ?? String(name.prefix(1)),
                imageData: agent?.iconImagePNGData
            )
        }
        guard !summaries.isEmpty else { return [] }
        let columnCount = 2
        let perColumn = Int(ceil(Double(summaries.count) / Double(columnCount)))
        return stride(from: 0, to: summaries.count, by: perColumn).map { start in
            Array(summaries[start ..< min(start + perColumn, summaries.count)])
        }
    }

    var body: some View {
        let statistics = historyStore.statistics(for: trendRange)
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: StatusMenuStyle.sectionSpacing) {
                    HStack {
                        Text("OneclickAI").font(.system(size: 16, weight: .bold))
                        Spacer()
                        Button {
                            if historyStore.isDamaged {
                                StatusBarController.shared.closePopover()
                                appState.openSettings(.history)
                            } else {
                                historyStore.isRecording.toggle()
                            }
                        } label: {
                            Label(historyStore.isRecording ? tr("记录已开") : tr("不记历史"),
                                  systemImage: historyStore.isRecording ? "clock" : "eye.slash")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(historyStore.isDamaged ? tr("无法读取本机历史，已暂停记录。") : tr("切换本机历史记录，不影响已有内容"))
                    }
                    header
                    quickActionButton
                    localActions
                    if historyStore.items.isEmpty {
                        if !appState.hasAccessibilityPermission {
                            Button {
                                StatusBarController.shared.closePopover()
                                appState.presentPermissionGuideIfNeeded()
                            } label: {
                                Label(tr("授权辅助功能以处理其他应用的选区"), systemImage: "lock.shield")
                                    .font(.callout)
                            }
                            .buttonStyle(.link)
                        } else {
                            Text(tr("先在其他应用中选中文本，再选择操作。")).foregroundStyle(.secondary).font(.callout)
                        }
                    } else {
                        overviewStrip(statistics.total)
                        agentStatisticsSection(statistics.total)
                        trendSection(statistics)
                    }
                }
                .padding(StatusMenuStyle.outerPadding)
            }

            Divider()
                .overlay(Color.white.opacity(0.08))

            footer
                .padding(.horizontal, StatusMenuStyle.outerPadding)
                .padding(.vertical, StatusMenuStyle.footerVerticalPadding)
        }
        .frame(width: 318, height: menuHeight)
        .background(.regularMaterial)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: StatusMenuStyle.compactSpacing) {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: StatusMenuStyle.compactSpacing),
                    GridItem(.flexible(), spacing: StatusMenuStyle.compactSpacing),
                ],
                spacing: StatusMenuStyle.compactSpacing
            ) {
                Button {
                    openCurrentApplicationConfiguration()
                } label: {
                    StatusMenuHeaderCard(
                        title: tr("选中应用"),
                        value: currentApplication.map { compactApplicationName($0.displayName) } ?? tr("未检测到应用"),
                        isSelected: false,
                        isInteractive: currentManagedPreset != nil
                    )
                }
                .buttonStyle(.plain)
                .disabled(currentManagedPreset == nil)

                Button {
                    toggleHeaderEditor(.agent)
                } label: {
                    StatusMenuHeaderCard(
                        title: "Agent",
                        value: menuAgent?.name ?? tr("未选择"),
                        isSelected: activeHeaderEditor == .agent,
                        isInteractive: currentManagedPreset != nil
                    )
                }
                .buttonStyle(.plain)
                .disabled(currentManagedPreset == nil)

                Button {
                    toggleHeaderEditor(.shortcut)
                } label: {
                    StatusMenuHeaderCard(
                        title: tr("快捷键"),
                        value: displayedShortcutValue,
                        isSelected: activeHeaderEditor == .shortcut,
                        isInteractive: currentManagedPreset != nil
                    )
                }
                .buttonStyle(.plain)
                .disabled(currentManagedPreset == nil)

                Button {
                    toggleHeaderEditor(.resultHandling)
                } label: {
                    StatusMenuHeaderCard(
                        title: tr("AI 完成后动作"),
                        value: resultHandlingManager.mode(for: currentApplication).displayName,
                        isSelected: activeHeaderEditor == .resultHandling,
                        isInteractive: currentManagedPreset != nil
                    )
                }
                .buttonStyle(.plain)
                .disabled(currentManagedPreset == nil)
            }

            if let preset = currentManagedPreset, let activeHeaderEditor {
                headerQuickEditor(for: activeHeaderEditor, preset: preset)
                    .transition(
                        reduceMotion
                            ? .identity
                            : .asymmetric(
                                insertion: .move(edge: .top).combined(with: .opacity),
                                removal: .opacity
                            )
                    )
            }
        }
    }

    private func runSelection(_ trigger: ExecutionTriggerTarget?) {
        let recorder = historyStore.recorder
        Task {
            await appState.processSelectionFromStatusMenu(in: currentApplication, trigger: trigger, recorder: recorder)
        }
    }

    private var quickActionButton: some View {
        HStack(spacing: 6) {
            Button {
                if appState.isProcessing {
                    appState.cancelCurrentProcessing()
                } else if let setup = quickSetup {
                    StatusBarController.shared.closePopover()
                    appState.openSettings(setup.tab)
                } else {
                    let target = menuAgent.map { ExecutionTriggerTarget.agent($0.id) }
                    runSelection(target)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: appState.isProcessing ? "stop.circle" : "sparkles")
                    Text(quickTitle).font(.callout.weight(.semibold)).lineLimit(1)
                    Spacer()
                    Image(systemName: "arrow.right")
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .statusMenuAccentActionSurface()
            }
            .buttonStyle(.plain)
            Menu {
                if let setup = quickSetup {
                    Button(setup.title) {
                        StatusBarController.shared.closePopover()
                        appState.openSettings(setup.tab)
                    }
                } else {
                    Section(tr("用 Agent 处理选区")) {
                        ForEach(agentManager.agents) { agent in
                            Button(String(agent.name.prefix(26))) {
                                runSelection(.agent(agent.id))
                            }
                        }
                    }
                }
                if workflowManager.blockingIssue != nil {
                    Button(tr("检查工作流设置")) {
                        StatusBarController.shared.closePopover()
                        appState.openSettings(.workflows)
                    }
                } else if !workflowManager.workflows.isEmpty {
                    Section(tr("执行 HTTP 工作流")) {
                        ForEach(workflowManager.workflows) { workflow in
                            Button(String(workflow.resolvedName.prefix(26))) {
                                runSelection(.workflow(workflow.id))
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 24, height: 30)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(appState.isProcessing)
            .help(tr("选择其他 Agent 或工作流"))
            .accessibilityLabel(tr("选择其他 Agent 或工作流"))
        }
    }

    private var quickSetup: (title: String, tab: SettingsTab)? {
        if agentManager.isDamaged { return (tr("检查 Agent 设置"), .agents) }
        if serviceRegistry.blockingIssue != nil { return (tr("检查供应商设置"), .services) }
        if serviceRegistry.enabledServices.isEmpty { return (tr("配置 AI 供应商"), .services) }
        return nil
    }

    private var quickTitle: String {
        if appState.isProcessing { return tr("取消当前请求") }
        if let setup = quickSetup { return setup.title }
        let name = menuAgent?.name ?? tr("选择 Agent")
        return tr("处理选区 · \(name)")
    }

    private var localActions: some View {
        let inWorkbench = !appState.hasAccessibilityPermission || currentApplication == nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(inWorkbench ? tr("工作台工具") : tr("选区工具"), systemImage: "lock.fill")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    StatusBarController.shared.closePopover()
                    appState.openWorkbench(.compare)
                } label: {
                    Label(tr("对比草稿"), systemImage: "rectangle.split.2x1")
                        .font(.callout)
                }
                .buttonStyle(.link)
                .keyboardShortcut("2", modifiers: [.command])
                .help(tr("打开本地对比，不读取其他应用的选区。"))
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                ForEach(LocalTextAction.allCases) { action in
                    Button {
                        if inWorkbench {
                            StatusBarController.shared.closePopover()
                            appState.openWorkbench(.tool(action))
                        } else {
                            Task { await appState.processSelectionFromStatusMenu(in: currentApplication, localAction: action) }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: action.icon).foregroundStyle(.tint).frame(width: 15)
                            Text(action.title).font(.callout).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 31)
                        .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(inWorkbench ? tr("在工作台使用此工具，不读取其他应用的选区。") : tr("在本机处理其他应用的选区，先预览结果。"))
                    .disabled(!inWorkbench && appState.isProcessing)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func overviewStrip(_ totals: HistoryStatistics.Counts) -> some View {
        HStack(spacing: StatusMenuStyle.compactSpacing) {
            StatusMenuSummaryCard(
                title: tr("全部记录"),
                value: "\(historyStore.items.count)"
            )
            StatusMenuSummaryCard(
                title: trendRange.shortTitle,
                value: "\(totals.invocations)"
            )
            StatusMenuSummaryCard(
                title: tr("自动写回"),
                value: "\(totals.autoApplied)"
            )
            StatusMenuSummaryCard(
                title: tr("服务"),
                value: "\(serviceRegistry.enabledServices.count)"
            )
        }
    }

    private func agentStatisticsSection(_ totals: HistoryStatistics.Counts) -> some View {
        let columns = agentSummaryColumns(totals)
        return VStack(alignment: .leading, spacing: StatusMenuStyle.sectionSpacing) {
            HStack {
                Text(tr("常用操作"))
                    .font(StatusMenuStyle.sectionTitleFont)
                Spacer()
                let range = trendRange.shortTitle, count = totals.byAgent.count
                Text(count == 1 ? tr("\(range) · 1 项") : tr("\(range) · \(count) 项"))
                    .font(StatusMenuStyle.metaFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if columns.isEmpty {
                StatusMenuEmptyState(
                    title: tr("暂无统计数据"),
                    message: tr("开始使用 OneclickAI 后，这里会显示最近 \(trendRange.shortTitle) 内最活跃的 Agent。")
                )
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(columns.enumerated()), id: \.offset) { index, column in
                        VStack(spacing: StatusMenuStyle.compactSpacing) {
                            ForEach(column) { summary in
                                StatusMenuAgentHeatmapRow(summary: summary)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(.horizontal, 5)

                        if index < columns.count - 1 {
                            Divider()
                                .overlay(Color.white.opacity(0.08))
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .statusMenuSectionSurface()
            }
        }
    }

    private func trendSection(_ statistics: HistoryStatistics) -> some View {
        let metric = trendMetric
        let compact = trendRange == .days30
        let peak = statistics.days.map { $0.counts[metric] }.max() ?? 0
        return VStack(alignment: .leading, spacing: StatusMenuStyle.sectionSpacing) {
            HStack {
                Text(tr("历史趋势"))
                    .font(StatusMenuStyle.sectionTitleFont)
                Spacer()
                Menu {
                    Picker(tr("时间范围"), selection: $trendRangeRawValue) {
                        ForEach(StatusMenuTrendRange.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Picker(tr("统计指标"), selection: $trendMetricRawValue) {
                        ForEach(StatusMenuTrendMetric.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Picker(tr("图表样式"), selection: $chartStyleRawValue) {
                        ForEach(StatusMenuChartStyle.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                } label: {
                    Text("\(trendRange.shortTitle) · \(trendMetric.title) · \(chartStyle.title)")
                        .font(.caption)
                }
                .fixedSize()
                .menuStyle(.borderlessButton)
            }

            Group {
                if peak == 0 {
                    StatusMenuEmptyState(
                        title: tr("暂无趋势数据"),
                        message: tr("完成一次 AI 处理后，这里会自动累计近 \(trendRange.shortTitle) 的调用趋势。")
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: StatusMenuStyle.trendContentHeight)
                } else {
                    Chart(statistics.days) { point in
                        switch chartStyle {
                        case .line:
                            LineMark(
                                x: .value(tr("日期"), point.date),
                                y: .value(tr("次数"), point.counts[metric])
                            )
                            .interpolationMethod(.linear)
                            .foregroundStyle(Color.accentColor)

                            PointMark(
                                x: .value(tr("日期"), point.date),
                                y: .value(tr("次数"), point.counts[metric])
                            )
                            .symbolSize(compact ? 20 : 50)
                            .foregroundStyle(Color.accentColor)
                        case .bar:
                            BarMark(
                                x: .value(tr("日期"), point.date),
                                y: .value(tr("次数"), point.counts[metric]),
                                width: .fixed(compact ? 5.5 : 16)
                            )
                            .foregroundStyle(Color.accentColor.gradient)
                            .cornerRadius(6)
                        }
                    }
                    .chartXScale(range: .plotDimension(padding: 16))
                    .chartYAxis {
                        AxisMarks(position: .leading)
                    }
                    .chartXAxis {
                        // Each mark is a day, not the interval until the next tick.
                        AxisMarks(preset: .aligned, values: statistics.axisDates) { value in
                            AxisGridLine()
                            AxisTick()
                            AxisValueLabel {
                                if let date = value.as(Date.self) {
                                    Text(date, format: .dateTime.month(.defaultDigits).day())
                                }
                            }
                        }
                    }
                    .frame(height: StatusMenuStyle.trendContentHeight)
                }
            }
            .padding(8)
            .statusMenuSectionSurface()

            HStack {
                Text(tr("总计 \(statistics.total[metric])"))
                    .font(StatusMenuStyle.bodyFont)
                Spacer()
                Text(tr("单日峰值 \(peak)"))
                    .font(StatusMenuStyle.metaFont)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: StatusMenuStyle.compactSpacing) {
            Button {
                StatusBarController.shared.closePopover()
                appState.openSettings(.workbench)
            } label: {
                Label(tr("工作台"), systemImage: "rectangle.split.2x1")
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .statusMenuSmallButtonSurface()
            }
            .buttonStyle(.plain)
            .keyboardShortcut("1", modifiers: [.command])
            Spacer()
            Button {
                StatusBarController.shared.closePopover()
                appState.openSettings(.general)
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: StatusMenuStyle.footerButtonSide, height: StatusMenuStyle.footerButtonSide)
                    .statusMenuSmallButtonSurface()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("打开设置"))
            .help(tr("打开设置"))

            Spacer()

            Button {
                StatusBarController.shared.closePopover()
                appState.openSettings(.history)
            } label: {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: StatusMenuStyle.footerButtonSide, height: StatusMenuStyle.footerButtonSide)
                    .statusMenuSmallButtonSurface()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("打开历史记录"))
            .help(tr("打开历史记录"))

            Spacer().frame(width: 2)

            Button {
                StatusBarController.shared.closePopover()
                NSApp.terminate(nil)
            } label: {
                Text(tr("退出应用"))
                    .font(StatusMenuStyle.bodyFont)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .statusMenuSmallButtonSurface()
            }
            .buttonStyle(.plain)
        }
    }

    private func compactApplicationName(_ name: String) -> String {
        switch name {
        case "Visual Studio Code":
            return "VS Code"
        case "Google Chrome":
            return "Chrome"
        default:
            return name
        }
    }

    private func toggleHeaderEditor(_ editor: StatusMenuHeaderEditor) {
        if reduceMotion {
            activeHeaderEditor = activeHeaderEditor == editor ? nil : editor
        } else {
            withAnimation(.easeInOut(duration: 0.16)) {
                activeHeaderEditor = activeHeaderEditor == editor ? nil : editor
            }
        }
    }

    @ViewBuilder
    private func headerQuickEditor(for editor: StatusMenuHeaderEditor, preset: KnownApplicationPreset) -> some View {
        switch editor {
        case .agent:
            StatusMenuQuickEditorCard(title: tr("当前应用 Agent"), trailingTitle: tr("打开应用页")) {
                openCurrentApplicationConfiguration()
            } content: {
                StatusMenuSelectionGroup {
                    StatusMenuHorizontalSelectionStrip {
                        ForEach(agentManager.agents) { agent in
                            StatusMenuSelectionChip(
                                title: agentDisplayName(for: agent.id),
                                isSelected: menuAgent?.id == agent.id,
                                fillsWidth: false
                            ) {
                                ensureManagedApplication(preset)
                                hotkeyManager.setPreferredAgent(agent.id, for: preset)
                                toggleHeaderEditor(.agent)
                            }
                        }
                    }
                }
            }
        case .shortcut:
            StatusMenuQuickEditorCard(
                title: tr("当前 Agent 快捷键"),
                trailingTitle: displayedAgentAssignment.map { $0.isGlobal ? tr("打开 Agent 页") : tr("打开应用页") },
                trailingAction: {
                    if displayedAgentAssignment?.isGlobal == true {
                        StatusBarController.shared.closePopover()
                        appState.openSettings(.agents)
                    } else {
                        openCurrentApplicationConfiguration()
                    }
                }
            ) {
                StatusMenuSelectionGroup {
                    if let assignment = displayedAgentAssignment {
                        VStack(alignment: .leading, spacing: StatusMenuStyle.compactSpacing) {
                            StatusMenuHorizontalSelectionStrip {
                                StatusMenuSelectionChip(
                                    title: "Fn",
                                    isSelected: assignment.mode == .fnKey,
                                    fillsWidth: false
                                ) {
                                    hotkeyManager.updateAgentShortcutMode(assignment.id, mode: .fnKey)
                                }
                                .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)

                                StatusMenuSelectionChip(
                                    title: tr("组合键"),
                                    isSelected: assignment.mode == .keyboardShortcut,
                                    fillsWidth: false
                                ) {
                                    hotkeyManager.updateAgentShortcutMode(assignment.id, mode: .keyboardShortcut)
                                }
                                StatusMenuShortcutSettingChip(
                                    title: tr("设置快捷键"),
                                    name: hotkeyManager.keyboardShortcutName(for: assignment),
                                    shortcutText: hotkeyManager.shortcutDescription(for: assignment),
                                    isEnabled: assignment.mode == .keyboardShortcut,
                                    onChange: { shortcut in
                                        hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                                    }
                                )
                            }

                            if let hint = hotkeyManager.shortcutConflictHint(for: assignment) {
                                Text(hint)
                                    .font(.caption2)
                                    .foregroundStyle(.red)
                            } else if let hint = hotkeyManager.fnUsageHint(for: assignment) {
                                Text(hint)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Text(tr("此 Agent 没有快捷键。可直接使用菜单栏处理选区，或在应用页设置快捷键。"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        case .resultHandling:
            StatusMenuQuickEditorCard(title: tr("完成后动作")) {
                StatusMenuSelectionGroup {
                    StatusMenuHorizontalSelectionStrip {
                        ForEach(AIResultHandlingAppOption.allCases) { option in
                            StatusMenuSelectionChip(
                                title: option == .followGlobal ? tr("跟随全局") : option.resolvedMode?.displayName ?? option.rawValue,
                                isSelected: resultHandlingManager.option(for: preset) == option,
                                fillsWidth: false
                            ) {
                                ensureManagedApplication(preset)
                                resultHandlingManager.setOption(option, for: preset)
                                toggleHeaderEditor(.resultHandling)
                            }
                        }
                    }
                }
            }
        }
    }

    private func ensureManagedApplication(_ preset: KnownApplicationPreset) {
        managedApplicationsStore.add(preset)
    }

    private func agentDisplayName(for agentID: UUID) -> String {
        let name = agentManager.agents.first(where: { $0.id == agentID })?.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let name, !name.isEmpty {
            return name
        }
        return tr("未命名 Agent")
    }

    private func openCurrentApplicationConfiguration() {
        guard let preset = currentManagedPreset else { return }
        ensureManagedApplication(preset)
        StatusBarController.shared.closePopover()
        appState.openApplicationSettings(for: preset)
    }
}

private enum StatusMenuHeaderEditor: Hashable {
    case agent
    case shortcut
    case resultHandling
}

private enum StatusMenuStyle {
    static let outerPadding: CGFloat = 13
    static let footerVerticalPadding: CGFloat = 4
    static let sectionSpacing: CGFloat = 9
    static let compactSpacing: CGFloat = 6
    static let trendContentHeight: CGFloat = 104
    static let footerButtonSide: CGFloat = 28
    static let sectionCardRadius: CGFloat = 16
    static let controlCardRadius: CGFloat = 14
    static let chipRadius: CGFloat = 11
    static let smallButtonRadius: CGFloat = 9
    static let stripCornerRadius: CGFloat = chipRadius
    static let stripEdgeFadeWidth: CGFloat = 10

    static let sectionTitleFont = Font.system(size: 16, weight: .semibold)
    static let metaFont = Font.system(size: 10, weight: .medium)
    static let smallLabelFont = Font.system(size: 11, weight: .medium)
    static let bodyFont = Font.system(size: 12, weight: .semibold)
    static let cardValueFont = Font.system(size: 13, weight: .semibold)
    static let summaryValueFont = Font.system(size: 16, weight: .bold)
}

private extension View {
    func statusMenuSectionSurface() -> some View {
        background(
            RoundedRectangle(cornerRadius: StatusMenuStyle.sectionCardRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.082),
                            Color.white.opacity(0.040),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: StatusMenuStyle.sectionCardRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.095))
        )
        .shadow(color: Color.black.opacity(0.09), radius: 8, y: 3)
    }

    func statusMenuControlSurface(selected: Bool = false) -> some View {
        background(
            RoundedRectangle(cornerRadius: StatusMenuStyle.controlCardRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: selected
                            ? [
                                Color.accentColor.opacity(0.16),
                                Color.accentColor.opacity(0.07),
                            ]
                            : [
                                Color.white.opacity(0.082),
                                Color.white.opacity(0.035),
                            ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: StatusMenuStyle.controlCardRadius, style: .continuous)
                .strokeBorder(selected ? Color.accentColor.opacity(0.30) : Color.white.opacity(0.085), lineWidth: selected ? 1.1 : 1)
        )
        .shadow(
            color: selected ? Color.accentColor.opacity(0.10) : Color.black.opacity(0.06),
            radius: selected ? 7 : 5,
            y: selected ? 2 : 2
        )
    }

    func statusMenuInsetSurface(radius: CGFloat) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.045),
                            Color.black.opacity(0.045),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.055))
        )
    }

    func statusMenuChipSurface(selected: Bool = false) -> some View {
        background(
            RoundedRectangle(cornerRadius: StatusMenuStyle.chipRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: selected
                            ? [
                                Color.accentColor.opacity(0.20),
                                Color.accentColor.opacity(0.08),
                            ]
                            : [
                                Color.white.opacity(0.09),
                                Color.white.opacity(0.02),
                            ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: StatusMenuStyle.chipRadius, style: .continuous)
                .strokeBorder(selected ? Color.accentColor.opacity(0.32) : Color.white.opacity(0.07))
        )
        .shadow(color: selected ? Color.accentColor.opacity(0.09) : .clear, radius: 4, y: 1)
    }

    func statusMenuSmallButtonSurface() -> some View {
        background(
            RoundedRectangle(cornerRadius: StatusMenuStyle.smallButtonRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.10),
                            Color.white.opacity(0.045),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: StatusMenuStyle.smallButtonRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07))
        )
    }

    func statusMenuAccentActionSurface() -> some View {
        background(
            RoundedRectangle(cornerRadius: StatusMenuStyle.controlCardRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.accentColor.opacity(0.18),
                            Color.accentColor.opacity(0.08),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: StatusMenuStyle.controlCardRadius, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.18))
        )
        .shadow(color: Color.accentColor.opacity(0.09), radius: 6, y: 2)
    }
}

private struct StatusMenuSummaryCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(StatusMenuStyle.summaryValueFont)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .monospacedDigit()

            Text(title)
                .font(StatusMenuStyle.smallLabelFont)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .allowsTightening(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .statusMenuSectionSurface()
    }
}

private struct StatusMenuHeaderCard: View {
    let title: String
    let value: String
    var isSelected = false
    var isInteractive = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(StatusMenuStyle.smallLabelFont)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(value)
                .font(StatusMenuStyle.cardValueFont)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, minHeight: 38, alignment: .topLeading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .statusMenuControlSurface(selected: isSelected)
        .saturation(isInteractive ? 1 : 0.94)
        .contentShape(RoundedRectangle(cornerRadius: StatusMenuStyle.controlCardRadius, style: .continuous))
    }
}

private struct StatusMenuQuickEditorCard<Content: View>: View {
    let title: String
    var trailingTitle: String? = nil
    var trailingAction: (() -> Void)? = nil
    let content: Content

    init(
        title: String,
        trailingTitle: String? = nil,
        trailingAction: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.trailingTitle = trailingTitle
        self.trailingAction = trailingAction
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: StatusMenuStyle.compactSpacing) {
            HStack {
                Text(title)
                    .font(StatusMenuStyle.metaFont.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let trailingTitle, let trailingAction {
                    Button(trailingTitle, action: trailingAction)
                        .buttonStyle(.plain)
                        .font(StatusMenuStyle.metaFont.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }

            content
        }
        .padding(8)
        .statusMenuSectionSurface()
    }
}

private struct StatusMenuSelectionGroup<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(5)
            .statusMenuInsetSurface(radius: StatusMenuStyle.controlCardRadius)
    }
}

private struct StatusMenuSelectionChip: View {
    let title: String
    let isSelected: Bool
    var fillsWidth = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(StatusMenuStyle.bodyFont)
                .frame(maxWidth: fillsWidth ? .infinity : nil)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.92))
                .statusMenuChipSurface(selected: isSelected)
        }
        .buttonStyle(.plain)
    }
}

private struct StatusMenuHorizontalSelectionStrip<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: StatusMenuStyle.compactSpacing) {
                content
            }
            .padding(.horizontal, 1)
        }
        .mask(
            HStack(spacing: 0) {
                LinearGradient(
                    colors: [.clear, .black],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: StatusMenuStyle.stripEdgeFadeWidth)

                Rectangle()
                    .fill(Color.black)

                LinearGradient(
                    colors: [.black, .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: StatusMenuStyle.stripEdgeFadeWidth)
            }
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StatusMenuShortcutRecorderChip: View {
    let name: KeyboardShortcuts.Name
    let isSelected: Bool
    let onActivate: () -> Void
    let onChange: (KeyboardShortcuts.Shortcut?) -> Void

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            KeyboardShortcuts.Recorder(for: name) { shortcut in
                onChange(shortcut)
            }
            .controlSize(.small)
            .scaleEffect(0.88)
            .fixedSize()
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 30, alignment: .center)
        .padding(.horizontal, 5)
        .padding(.vertical, 4)
        .statusMenuChipSurface(selected: isSelected)
        .contentShape(RoundedRectangle(cornerRadius: StatusMenuStyle.chipRadius, style: .continuous))
        .simultaneousGesture(
            TapGesture().onEnded {
                onActivate()
            }
        )
    }
}

private struct StatusMenuShortcutSettingChip: View {
    let title: String
    let name: KeyboardShortcuts.Name
    let shortcutText: String
    let isEnabled: Bool
    let onChange: (KeyboardShortcuts.Shortcut?) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(StatusMenuStyle.bodyFont)
                .foregroundStyle(isEnabled ? Color.primary : Color.secondary)

            if isEnabled {
                KeyboardShortcuts.Recorder(for: name) { shortcut in
                    onChange(shortcut)
                }
                .controlSize(.small)
                .scaleEffect(0.84)
                .fixedSize()
            } else {
                Text(shortcutText == ShortcutMode.keyboardShortcut.displayName ? tr("待录制") : shortcutText)
                    .font(StatusMenuStyle.smallLabelFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .statusMenuChipSurface(selected: isEnabled)
        .opacity(isEnabled ? 1 : 0.82)
    }
}

private struct StatusMenuAgentHeatmapRow: View {
    let summary: StatusMenuAgentSummary
    @AppStorage(PreferenceKeys.showAgentIcons) private var showAgentIcons = true

    var body: some View {
        HStack(spacing: 4) {
            if showAgentIcons {
                AgentIconBadgeView(imageData: summary.imageData, text: summary.badgeText, size: 22)
            }

            Text(summary.name)
                .font(StatusMenuStyle.bodyFont)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(1)

            Spacer(minLength: 4)

            Text(summary.formattedCount)
                .font(StatusMenuStyle.bodyFont)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .monospacedDigit()
                .frame(minWidth: 20, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StatusMenuEmptyState: View {
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: StatusMenuStyle.compactSpacing) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
            Text(title)
                .font(StatusMenuStyle.sectionTitleFont)
            Text(message)
                .font(StatusMenuStyle.metaFont)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .statusMenuSectionSurface()
    }
}

private struct StatusMenuAgentSummary: Identifiable {
    let name: String
    let count: Int
    let iconText: String
    let imageData: Data?

    var id: String { name }

    var badgeText: String {
        let trimmed = iconText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        guard let first = name.trimmingCharacters(in: .whitespacesAndNewlines).first else { return "AI" }
        return String(first).uppercased()
    }

    var formattedCount: String {
        count.formatted(.number.notation(.compactName))
    }
}
