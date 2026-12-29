import SwiftUI

struct GeneralSettingsTab: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(tr("通用"), systemImage: "gearshape")
                    .font(.system(size: 20, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 24)
            .frame(height: 60)
            Picker(tr("通用"), selection: $appState.generalSection) {
                ForEach(GeneralSettingsSection.allCases) { section in
                    Text(section.title).tag(section)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.bottom, 6)

            Group {
                switch appState.generalSection {
                case .permissions: GeneralPermissionsDetailView()
                case .workflow: GeneralWorkflowDetailView()
                case .resultWindow: GeneralResultWindowDetailView()
                case .appearance: GeneralAppearanceDetailView()
                }
            }
            .scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

enum GeneralSettingsSection: String, CaseIterable, Identifiable {
    case permissions, workflow, resultWindow, appearance
    var id: String { rawValue }

    var title: String {
        switch self {
        case .permissions: tr("权限与状态")
        case .workflow: tr("默认处理")
        case .resultWindow: tr("结果窗口")
        case .appearance: tr("外观与菜单栏")
        }
    }

    var keywords: String {
        switch self {
        case .permissions: "权限 辅助功能 输入监控 监控键盘输入 fn accessibility permission input monitoring"
        case .workflow: "自动选中 并发比较供应商结果 默认动作 回填 服务策略 preview selection parallel processing"
        case .resultWindow: "结果窗口 操作按钮布局 智能停靠 快捷键 键盘优先 自动关闭 置顶 试一试 result panel sample layout docking keyboard shortcut"
        case .appearance: "语言 外观 统计图表 菜单栏 深色 英文 language appearance menu bar trend dark"
        }
    }
}

private struct GeneralPermissionsDetailView: View {
    @ViewState private var checkedAccess = false
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    var body: some View {
        Form {
            Section(tr("辅助功能权限")) {
                LabeledContent(tr("当前状态")) {
                    Label(
                        appState.accessibilityStatus,
                        systemImage: appState.hasAccessibilityPermission && appState.permissionTarget == nil ? "checkmark.shield.fill" : "exclamationmark.shield"
                    )
                    .foregroundStyle(appState.hasAccessibilityPermission && appState.permissionTarget == nil ? .green : .orange)
                }

                ViewThatFits(in: .horizontal) {
                    HStack { accessibilityActions }.fixedSize()
                    VStack(alignment: .leading) { accessibilityActions }
                }
                if checkedAccess && !appState.hasAccessibilityPermission {
                    Text(PermissionGuideView.recoveryInstructions)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    if let url = PermissionCoachView.installedURL {
                        Button(tr("在访达中显示")) {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }
                    }
                }
            }

            Section(tr("监控键盘输入")) {
                Button(tr("刷新快捷键注册")) {
                    hotkeyManager.refreshRegistration()
                }
                if hotkeyManager.requiresFnEventTap {
                    LabeledContent(tr("当前状态")) {
                        Label(
                            appState.inputMonitoringPermissionStatus.displayName,
                            systemImage: appState.inputMonitoringPermissionStatus.systemImage
                        )
                        .foregroundStyle(inputMonitoringTint)
                    }

                    Text(tr("部分 Mac 需要此权限才能使用 Fn 单键。未授权时，打开系统设置即可跟随浮窗完成设置。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ViewThatFits(in: .horizontal) {
                        HStack { monitoringActions }.fixedSize()
                        VStack(alignment: .leading) { monitoringActions }
                    }
                } else {
                    Text(tr("当前没有任何快捷键规则使用 Fn 单键，因此通常不需要输入监控权限。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

        }
        .formStyle(.grouped)
        .onAppear { appState.refreshPermissionsOnActivation() }
    }

    @ViewBuilder private var accessibilityActions: some View {
        Button(tr("请求辅助功能权限")) {
            appState.requestAccessibilityPermissionFromGuide()
        }
        Button(tr("打开系统辅助功能设置")) {
            appState.openAccessibilitySettingsFromGuide()
        }
        Button(tr("重新检查")) {
            appState.recheckPermissionsFromGuide()
            checkedAccess = true
        }
    }

    @ViewBuilder private var monitoringActions: some View {
        Button(tr("请求输入监控权限")) {
            appState.requestInputMonitoringPermissionFromGuide()
        }

        Button(tr("打开输入监控设置")) {
            appState.openInputMonitoringSettingsFromGuide()
        }

        Button(tr("重新检查权限状态")) {
            appState.recheckPermissionsFromGuide()
        }
    }

    private var inputMonitoringTint: Color {
        switch appState.inputMonitoringPermissionStatus {
        case .granted:
            return .green
        case .denied:
            return .orange
        case .unknown:
            return hotkeyManager.requiresFnEventTap ? .yellow : .secondary
        }
    }
}

private struct GeneralWorkflowDetailView: View {
    @EnvironmentObject private var autoSelectionManager: AutoSelectionManager
    @EnvironmentObject private var resultHandlingManager: ResultHandlingManager
    @AppStorage(PreferenceKeys.useParallelServiceRace) private var useParallelServiceRace = false
    @AppStorage(PreferenceKeys.parallelServiceMaxConcurrency) private var parallelServiceMaxConcurrency = 2

    var body: some View {
        Form {
            Section(tr("无选区时自动选中")) {
                Picker(tr("默认行为"), selection: $autoSelectionManager.defaultMode) {
                    ForEach(AutoSelectionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Text(tr("没有选中文字时，可先自动选中当前行或段落，再执行快捷键对应的 Agent 或工作流。可在“应用”中为单个应用另行设置。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(tr("默认动作")) {
                Picker(tr("AI 完成后默认动作"), selection: $resultHandlingManager.defaultMode) {
                    ForEach(AIResultHandlingMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            }

            Section(tr("服务策略")) {
                Toggle(tr("并发比较供应商结果"), isOn: $useParallelServiceRace)
                Picker(tr("最大并发数"), selection: $parallelServiceMaxConcurrency) {
                    Text("2").tag(2)
                    Text("3").tag(3)
                    Text("4").tag(4)
                }
                .disabled(!useParallelServiceRace)
                Text(tr("使用“仅浮窗显示”时，开启此选项会把同一份文字发给该 Agent 允许的多个已启用供应商。首个成功的回复将作为主结果。关闭此选项或使用自动写回时，会按优先级逐个尝试。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(tr("达到最大并发数后，其他供应商会排队等待。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct GeneralResultWindowDetailView: View {
    @EnvironmentObject private var appState: AppState
    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var resultWindowActionLayout = ResultWindowActionLayout.followMouse.rawValue
    @ViewState private var exampleBlocked = false
    @AppStorage(PreferenceKeys.resultKeyboardFirst) private var keyboardFirst = false
    @AppStorage(PreferenceKeys.resultFloatingDisplayDuration) private var resultFloatingDisplayDuration = 6.0
    @AppStorage(PreferenceKeys.resultWindowPositionMode) private var resultWindowPositionMode = ResultWindowPositionMode.mouseRight.rawValue
    @AppStorage(PreferenceKeys.pinResultWindowWhenDisplayed) private var pinResultWindowWhenDisplayed = false
    @AppStorage(PreferenceKeys.resultWindowMaxHeightPercentage) private var resultWindowMaxHeightPercentage = ResultWindowMaxHeightOption.percent60.rawValue
    @AppStorage(PreferenceKeys.resultWindowExpandGroupsByDefault) private var resultWindowExpandGroupsByDefault = true

    var body: some View {
        Form {
            Section(tr("窗口布局")) {
                Picker(tr("窗口位置"), selection: $resultWindowPositionMode) {
                    ForEach(ResultWindowPositionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode.rawValue)
                    }
                }
                Toggle(tr("显示时自动置顶"), isOn: $pinResultWindowWhenDisplayed)
                Picker(tr("最大高度"), selection: $resultWindowMaxHeightPercentage) {
                    ForEach(ResultWindowMaxHeightOption.allCases) { option in
                        Text(option.displayName).tag(option.rawValue)
                    }
                }
            }

            Section {
                Picker(tr("操作按钮布局"), selection: $resultWindowActionLayout) {
                    ForEach(ResultWindowActionLayout.allCases) { layout in
                        Text(layout.displayName).tag(layout.rawValue)
                    }
                }

                Text((ResultWindowActionLayout(rawValue: resultWindowActionLayout) ?? .followMouse).descriptionText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(tr("键盘操作")) {
                VStack(alignment: .leading, spacing: 5) {
                    Button(tr("用示例试一试")) { exampleBlocked = !appState.tryResultKeyboard() }
                        .disabled(appState.isProcessing)
                    if exampleBlocked {
                        Text(tr("请先结束当前任务并关闭已有结果窗口。"))
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Text(tr("无需授权或配置供应商。复制会更新剪贴板，追问和写回仅作演示。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle(tr("键盘优先"), isOn: $keyboardFirst)
                Text(tr("用快捷键调用 Agent 或工作流时，选取文字后立即聚焦浮窗。关闭时可继续在原应用输入。"))
                    .font(.caption).foregroundStyle(.secondary)
                ResultFocusShortcutRow()
                ResultKeyBindingRows()
                Text(tr("按住 ⌘ 查看提示。Tab 选择，空格执行，/ 追问。⌥↑↓ 浏览不同结果，空格采用。Esc 收起追问或退出浮窗，置顶时保留窗口。"))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section(tr("服务分组")) {
                Toggle(tr("默认展开服务分组"), isOn: $resultWindowExpandGroupsByDefault)
                Text(resultWindowExpandGroupsByDefault
                     ? tr("结果页默认展开各服务正文，主结果会固定置顶。")
                     : tr("结果页默认仅展示各服务标题行，点击后再展开正文，主结果仍固定置顶。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(tr("自动关闭")) {
                HStack {
                    Stepper(value: $resultFloatingDisplayDuration, in: 0 ... 30, step: 1) {
                        Text(tr("结果浮窗显示时长"))
                    }
                    Spacer()
                    Text(resultFloatingDisplayDuration <= 0 ? tr("手动关闭") : tr("\(Int(resultFloatingDisplayDuration)) 秒"))
                        .foregroundStyle(.secondary)
                }
                Button(tr("重置窗口位置与大小")) {
                    FloatingPanel.shared.resetResultWindowFrame()
                }
            }

            Section(tr("说明")) {
                Text(tr("结果窗口支持显示在鼠标右侧、鼠标附近、屏幕右侧、屏幕中央或记住上次位置。0 秒表示不自动消失；若窗口已置顶则不会自动关闭。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct GeneralAppearanceDetailView: View {
    @EnvironmentObject private var appState: AppState
    @AppStorage(InterfaceLanguage.preferenceKey) private var language = InterfaceLanguage.system.rawValue
    @AppStorage(PreferenceKeys.appearancePreference) private var appearancePreference = AppearancePreference.system.rawValue
    @AppStorage(PreferenceKeys.showAgentIcons) private var showAgentIcons = true
    @AppStorage(PreferenceKeys.statusMenuTrendRange) private var statusMenuTrendRange = StatusMenuTrendRange.days7.rawValue
    @AppStorage(PreferenceKeys.statusMenuTrendMetric) private var statusMenuTrendMetric = StatusMenuTrendMetric.invocations.rawValue
    @AppStorage(PreferenceKeys.statusMenuChartStyle) private var statusMenuChartStyle = StatusMenuChartStyle.line.rawValue

    var body: some View {
        Form {
            Section(tr("外观")) {
                Picker(tr("界面语言"), selection: $language) {
                    Text(tr("跟随系统")).tag(InterfaceLanguage.system.rawValue)
                    Text(verbatim: "English").tag(InterfaceLanguage.english.rawValue)
                    Text(verbatim: "简体中文").tag(InterfaceLanguage.simplifiedChinese.rawValue)
                }
                if language != InterfaceLanguage.selection.rawValue {
                    Text(tr("下次启动时生效。已保存的 Agent 名称、提示词和历史不会改变。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Picker(tr("界面外观"), selection: $appearancePreference) {
                    Text(tr("跟随系统")).tag(AppearancePreference.system.rawValue)
                    Text(tr("浅色")).tag(AppearancePreference.light.rawValue)
                    Text(tr("深色")).tag(AppearancePreference.dark.rawValue)
                }
                .onChange(of: appearancePreference) { _ in
                    appState.applyAppearancePreference()
                }
            }

            Section(tr("菜单栏")) {
                Text(tr("点星光图标打开扇形菜单，也可以按住图标滑向操作后松开。直接输入以搜索，右键查看详情和历史趋势。"))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle(tr("显示 Agent 图标"), isOn: $showAgentIcons)
                Text(tr("关闭后，菜单中的 Agent 仅显示名称。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker(tr("默认时间范围"), selection: $statusMenuTrendRange) {
                    ForEach(StatusMenuTrendRange.allCases) { range in
                        Text(range.title).tag(range.rawValue)
                    }
                }

                Picker(tr("默认趋势指标"), selection: $statusMenuTrendMetric) {
                    ForEach(StatusMenuTrendMetric.allCases) { metric in
                        Text(metric.title).tag(metric.rawValue)
                    }
                }

                Picker(tr("默认图表样式"), selection: $statusMenuChartStyle) {
                    ForEach(StatusMenuChartStyle.allCases) { style in
                        Text(style.title).tag(style.rawValue)
                    }
                }

                Text(tr("这些设置会直接影响菜单栏面板中的 Agent 显示方式与历史趋势默认展示。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
