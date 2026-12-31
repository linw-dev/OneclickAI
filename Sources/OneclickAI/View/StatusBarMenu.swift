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
    @ViewState private var editingShortcut = false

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
        StatusCommandCatalog.menuAgent(for: currentApplication, agents: agentManager.agents, hotkeys: hotkeyManager)
    }

    private var displayedAgentAssignment: AgentShortcutAssignment? {
        guard let id = menuAgent?.id else { return nil }
        return currentEffectiveAssignments.first(where: { $0.agentID == id })
    }

    private var displayedShortcutValue: String {
        guard let assignment = displayedAgentAssignment else { return tr("未配置") }
        return hotkeyManager.shortcutDescription(for: assignment)
    }

    static let emptyHeight: CGFloat = 320
    static let historyHeight: CGFloat = 590

    static func menuSize(hasHistory: Bool) -> NSSize {
        let preferred = hasHistory ? historyHeight : emptyHeight
        let available = (NSScreen.main?.visibleFrame.height ?? 750) - 42
        return NSSize(width: 356, height: min(preferred, max(1, available)))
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
        let size = Self.menuSize(hasHistory: !historyStore.items.isEmpty)
        VStack(spacing: 0) {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: StatusMenuStyle.sectionSpacing) {
                        masthead
                        header
                        quickActionButton
                        if historyStore.items.isEmpty {
                            guidance
                        } else {
                            let statistics = historyStore.statistics(for: trendRange)
                            overviewStrip(statistics.total)
                            Divider()
                            agentStatisticsSection(statistics.total)
                            trendSection(statistics)
                        }
                    }
                    .padding(StatusMenuStyle.outerPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: editingShortcut) { isOpen in
                    if isOpen { scroll.scrollTo("shortcutEditor") }
                }
            }
            Divider()
            footer
                .padding(.horizontal, StatusMenuStyle.outerPadding)
                .frame(height: 44)
        }
        .frame(width: size.width, height: size.height)
        .background(.regularMaterial)
    }

    private var masthead: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 26, height: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("OneclickAI").font(.system(size: 15, weight: .semibold))
                if !appState.isProcessing { UpdateMenuButton(reminderOnly: false).buttonStyle(.plain) }
            }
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
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(historyStore.isRecording ? Color.accentColor : .secondary)
                    .frame(height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(historyStore.isDamaged ? tr("无法读取本机历史，已暂停记录。") : tr("切换本机历史记录，不影响已有内容"))
        }
    }

    @ViewBuilder
    private var guidance: some View {
        if !appState.hasAccessibilityPermission {
            Button {
                StatusBarController.shared.closePopover()
                appState.presentPermissionGuideIfNeeded()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "lock.shield")
                    Text(tr("授权辅助功能以处理其他应用的选区"))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").imageScale(.small)
                }
                .font(.callout)
                .foregroundStyle(.tint)
                .frame(minHeight: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            Text(tr("先在其他应用中选中文本，再选择操作。"))
                .foregroundStyle(.secondary)
                .font(.callout)
                .frame(minHeight: 22)
        }
    }

    private var header: some View {
        let preset = currentManagedPreset
        let agent = menuAgent
        return VStack(spacing: 0) {
            Button {
                openCurrentApplicationConfiguration()
            } label: {
                StatusMenuRule(title: tr("当前应用"), symbol: "macwindow", color: .blue,
                               value: currentApplication.map { compactApplicationName($0.displayName) } ?? tr("未检测到应用"),
                               indicator: "chevron.right")
            }
            .buttonStyle(.plain)
            Divider().padding(.leading, 36)
            Menu {
                if let preset {
                    Picker(tr("当前应用 Agent"), selection: Binding(
                        get: { menuAgent?.id },
                        set: { id in
                            guard let id, agentManager.agents.contains(where: { $0.id == id }) else { return }
                            ensureManagedApplication(preset)
                            hotkeyManager.setPreferredAgent(id, for: preset)
                        }
                    )) {
                        ForEach(agentManager.agents) { item in
                            Text(verbatim: agentDisplayName(for: item.id)).tag(Optional(item.id))
                        }
                    }
                    .pickerStyle(.inline)
                    Divider()
                    Button(tr("打开应用页")) { openCurrentApplicationConfiguration() }
                }
            } label: {
                StatusMenuRule(title: tr("首选 Agent"), symbol: "sparkles", color: .indigo,
                               value: agent?.name ?? tr("未选择"))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            Divider().padding(.leading, 36)
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.14)) {
                    editingShortcut.toggle()
                }
            } label: {
                StatusMenuRule(title: tr("快捷键"), symbol: "keyboard", color: .secondary,
                               value: displayedShortcutValue, indicator: editingShortcut ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(.plain)
            if editingShortcut, preset != nil {
                shortcutEditor
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .id("shortcutEditor")
            }
            Divider().padding(.leading, 36)
            Menu {
                if let preset {
                    if let override = agent?.outputMode {
                        Text(tr("首选动作已单独设置为「\(override.displayName)」，优先于应用规则。"))
                        Divider()
                    }
                    Picker(tr("完成后动作"), selection: Binding(
                        get: { resultHandlingManager.option(for: preset) },
                        set: { option in
                            ensureManagedApplication(preset)
                            resultHandlingManager.setOption(option, for: preset)
                        }
                    )) {
                        ForEach(AIResultHandlingAppOption.allCases) { option in
                            Text(option.title(globalMode: resultHandlingManager.defaultMode)).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    if agent?.outputMode != nil {
                        Divider()
                        Button(tr("动作库")) {
                            StatusBarController.shared.closePopover()
                            appState.openSettings(.actions)
                        }
                    }
                }
            } label: {
                StatusMenuRule(title: tr("完成后"), symbol: "arrow.turn.down.right", color: .teal,
                               value: (agent?.outputMode ?? resultHandlingManager.mode(for: currentApplication)).displayName)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
        }
        .disabled(preset == nil)
        .padding(3)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }

    private func runSelection(_ trigger: ExecutionTriggerTarget?) {
        let recorder = historyStore.recorder
        Task {
            await appState.processSelectionFromStatusMenu(in: currentApplication, trigger: trigger, recorder: recorder)
        }
    }

    private var quickActionButton: some View {
        let running = appState.isProcessing
        let setup = quickSetup
        let agent = menuAgent
        // An HTTP-only user can select a workflow without setting up an AI service.
        // A generic button must never run a workflow implicitly.
        let choose = setup != nil && workflowManager.blockingIssue == nil &&
            workflowManager.workflows.contains { $0.selectionSetupIssue == nil }
        let title: String = {
            if running { return tr("取消当前请求") }
            if choose { return tr("打开动作面板") }
            if let setup { return setup.title }
            let name = agent?.name ?? tr("选择 Agent")
            return tr("处理选区 · \(name)")
        }()
        return HStack(spacing: 6) {
            Button {
                // Bind the click to the operation shown. A late cancellation
                // must not become a new request if processing just finished.
                guard running == appState.isProcessing else { return }
                if running {
                    appState.cancelCurrentProcessing()
                } else if choose {
                    appState.openPalette(for: currentApplication)
                } else if let setup {
                    StatusBarController.shared.closePopover()
                    appState.openSettings(setup.tab)
                } else if let agent, agent.id == menuAgent?.id {
                    runSelection(.agent(agent.id))
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: running ? "stop.circle" : "sparkles")
                    Text(verbatim: title).font(.callout.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.right")
                }
                .padding(.horizontal, 4)
                .frame(height: 25)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderedProminent)
            .tint(appState.isProcessing ? Color.red : Color.accentColor)
            .controlSize(.regular)
            Menu {
                Button(tr("打开动作面板")) { appState.openPalette(for: currentApplication) }
                Divider()
                if let setup {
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
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 32)
                    .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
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
        if agentManager.isDamaged || agentManager.agents.isEmpty { return (tr("检查 Agent 设置"), .agents) }
        if serviceRegistry.blockingIssue != nil { return (tr("检查供应商设置"), .services) }
        if serviceRegistry.enabledServices.isEmpty { return (tr("配置 AI 供应商"), .services) }
        return nil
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
                            .symbolSize(compact ? 8 : 26)
                            .foregroundStyle(Color.accentColor)
                        case .bar:
                            BarMark(
                                x: .value(tr("日期"), point.date),
                                y: .value(tr("次数"), point.counts[metric]),
                                width: .fixed(compact ? 5.5 : 16)
                            )
                            .foregroundStyle(Color.accentColor.opacity(0.84))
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
            .padding(.horizontal, 2)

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
        HStack(spacing: 16) {
            Button {
                StatusBarController.shared.closePopover()
                appState.openSettings(.general)
            } label: {
                Label(tr("设置"), systemImage: "gearshape")
            }
            .help(tr("打开设置"))
            Button {
                StatusBarController.shared.closePopover()
                appState.openSettings(.history)
            } label: {
                Label(tr("历史记录"), systemImage: "clock")
            }
            .help(tr("打开历史记录"))
            Spacer()
            Divider().frame(height: 16)
            Button {
                StatusBarController.shared.closePopover()
                NSApp.terminate(nil)
            } label: {
                Label(tr("退出应用"), systemImage: "power")
            }
        }
        .buttonStyle(.borderless)
        .tint(Color.secondary)
        .font(.system(size: 12, weight: .medium))
        .lineLimit(1)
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

    private var shortcutEditor: some View {
        let current = displayedAgentAssignment
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("当前 Agent 快捷键")).foregroundStyle(.secondary)
                Spacer()
                Button(current.map { $0.isGlobal ? tr("打开 Agent 页") : tr("打开应用页") } ?? tr("打开应用页")) {
                    if current?.isGlobal == true {
                        StatusBarController.shared.closePopover()
                        appState.openSettings(.agents)
                    } else {
                        openCurrentApplicationConfiguration()
                    }
                }
                .buttonStyle(.link)
            }
            if let assignment = current {
                HStack {
                    Picker(tr("快捷键"), selection: Binding(
                        get: { assignment.mode },
                        set: { mode in
                            guard mode != .fnKey || hotkeyManager.canSelectFn(for: assignment) else { return }
                            hotkeyManager.updateAgentShortcutMode(assignment.id, mode: mode)
                        }
                    )) {
                        Text("Fn").tag(ShortcutMode.fnKey)
                            .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                        Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    if assignment.mode == .keyboardShortcut {
                        KeyboardShortcuts.Recorder(for: hotkeyManager.keyboardShortcutName(for: assignment)) { shortcut in
                            hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                        }
                        .controlSize(.small)
                        .accessibilityLabel(tr("设置快捷键"))
                    }
                }
                if let hint = hotkeyManager.shortcutConflictHint(for: assignment) {
                    Text(hint).foregroundStyle(.red)
                } else if let hint = hotkeyManager.fnUsageHint(for: assignment) {
                    Text(hint).foregroundStyle(.secondary)
                }
            } else {
                Text(tr("此 Agent 没有快捷键。可直接使用菜单栏处理选区，或在应用页设置快捷键。"))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.callout)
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

private enum StatusMenuStyle {
    static let outerPadding: CGFloat = 14
    static let sectionSpacing: CGFloat = 11
    static let compactSpacing: CGFloat = 6
    static let trendContentHeight: CGFloat = 90
    static let sectionTitleFont = Font.system(size: 13, weight: .semibold)
    static let metaFont = Font.system(size: 11)
    static let smallLabelFont = Font.system(size: 11)
    static let bodyFont = Font.system(size: 12, weight: .medium)
    static let summaryValueFont = Font.system(size: 18, weight: .semibold, design: .rounded)
}

private struct StatusMenuRule: View {
    let title: String
    let symbol: String
    let color: Color
    let value: String
    var indicator: String = "chevron.up.chevron.down"
    @ViewState private var hovered = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(color)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(title).foregroundStyle(.secondary).layoutPriority(1)
            Spacer(minLength: 2)
            Text(verbatim: value)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
                .truncationMode(.middle)
            Image(systemName: indicator)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 12)
                .foregroundStyle(.secondary)
                .opacity(enabled ? 1 : 0)
                .accessibilityHidden(true)
        }
        .font(.system(size: 13))
        .lineLimit(1)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 31)
        .background(Color.primary.opacity(hovered && enabled ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .accessibilityElement(children: .combine)
        .help(value)
    }
}

private struct StatusMenuSummaryCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 3) {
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
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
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
