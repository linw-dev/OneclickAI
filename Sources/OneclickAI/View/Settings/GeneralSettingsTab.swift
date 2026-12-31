import SwiftUI

struct GeneralSettingsTab: View {
    @EnvironmentObject private var appState: AppState

    @ViewState private var checkedAccess = false

    var body: some View {
        VStack(spacing: 0) {
            SettingsPageHeader(.general) {
                if appState.generalSection == .permissions {
                    Button {
                        appState.recheckPermissionsFromGuide()
                        checkedAccess = true
                    } label: {
                        Label(tr("重新检查"), systemImage: "arrow.clockwise")
                    }
                }
            }
            SettingsTabs(selection: $appState.generalSection,
                         items: GeneralSettingsSection.allCases.map { ($0, $0.title) })

            Group {
                switch appState.generalSection {
                case .permissions: GeneralPermissionsDetailView(checkedAccess: checkedAccess)
                case .workflow: GeneralWorkflowDetailView()
                case .resultWindow: GeneralResultWindowDetailView()
                case .appearance: GeneralAppearanceDetailView()
                case .updates: SoftwareUpdateSettings()
                }
            }
            .scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

enum GeneralSettingsSection: String, CaseIterable, Identifiable {
    case permissions, workflow, resultWindow, appearance, updates
    var id: String { rawValue }

    var title: String {
        switch self {
        case .permissions: tr("权限与状态")
        case .workflow: tr("默认处理")
        case .resultWindow: tr("结果窗口")
        case .appearance: tr("外观与菜单栏")
        case .updates: tr("软件更新")
        }
    }

    var keywords: String {
        switch self {
        case .permissions: "权限 辅助功能 输入监控 监控键盘输入 fn accessibility permission input monitoring"
        case .workflow: "动作面板 面板快捷键 action palette shortcut 自动选中 并发比较供应商结果 默认动作 回填 服务策略 preview selection parallel processing"
        case .resultWindow: "结果窗口 操作按钮布局 智能停靠 快捷键 键盘优先 自动关闭 置顶 试一试 result panel sample layout docking keyboard shortcut"
        case .updates: "版本 软件更新 检查更新 自动检查 更新提醒 update updates check version release sparkle"
        case .appearance: "语言 外观 统计图表 菜单栏 深色 英文 language appearance menu bar trend dark"
        }
    }
}

private struct GeneralPermissionsDetailView: View {
    let checkedAccess: Bool
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    private var hasAccess: Bool {
        appState.hasAccessibilityPermission && appState.permissionTarget == nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                card(tr("辅助功能"), icon: "accessibility",
                     message: appState.permissionTarget.map { tr("请允许 OneclickAI 访问 \($0.displayName)。") }
                         ?? tr("通过菜单栏或快捷键读取其他应用的选区并定位浮窗。按你的设置或操作，可替换选区或追加结果。")) {
                    Label(appState.accessibilityStatus, systemImage: hasAccess ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(hasAccess ? Color.settingsAccent : .orange)
                } controls: {
                    HStack(spacing: 8) {
                        if !hasAccess || !appState.hasFullAccessibility {
                            Button(tr("请求权限")) { appState.requestAccessibilityPermissionFromGuide() }
                                .buttonStyle(SettingsActionStyle(prominent: !hasAccess))
                                .accessibilityLabel(tr("请求辅助功能权限"))
                        }
                        Button(tr("打开系统设置")) { appState.openAccessibilitySettingsFromGuide() }
                            .accessibilityLabel(tr("打开系统辅助功能设置"))
                    }
                    if checkedAccess && !appState.hasAccessibilityPermission {
                        Text(PermissionGuideView.recoveryInstructions)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                        if let url = PermissionCoachView.installedURL {
                            Button(tr("在访达中显示")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        }
                    }
                }

                let needsFn = hotkeyManager.requiresFnEventTap
                card(tr("监控键盘输入"), icon: "keyboard",
                     message: needsFn ? tr("部分 Mac 需要此权限才能使用 Fn 单键。未授权时，打开系统设置即可跟随浮窗完成设置。")
                                      : tr("当前没有任何快捷键规则使用 Fn 单键，因此通常不需要输入监控权限。")) {
                    if needsFn {
                        Label(appState.inputMonitoringPermissionStatus.displayName,
                              systemImage: appState.inputMonitoringPermissionStatus.systemImage)
                            .foregroundStyle(inputMonitoringTint)
                    }
                } controls: {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { monitoringActions }.fixedSize()
                        VStack(alignment: .leading, spacing: 8) { monitoringActions }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
        .onAppear { appState.refreshPermissionsOnActivation() }
    }

    private func card<Status: View, Controls: View>(_ title: String, icon: String, message: String,
                                                   @ViewBuilder status: () -> Status,
                                                   @ViewBuilder controls: () -> Controls) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .frame(width: 38, height: 38)
                .foregroundStyle(Color.settingsAccent)
                .background(Color.settingsSelection, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(title).font(.system(size: 15, weight: .semibold))
                        Spacer()
                        status().font(.system(size: 13, weight: .medium))
                    }
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.settingsMuted)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                controls().buttonStyle(SettingsActionStyle())
            }
        }
        .padding(18)
        .settingsSurface()
    }

    @ViewBuilder private var monitoringActions: some View {
        if hotkeyManager.requiresFnEventTap {
            if appState.inputMonitoringPermissionStatus != .granted {
                Button(tr("请求权限")) { appState.requestInputMonitoringPermissionFromGuide() }
                    .accessibilityLabel(tr("请求输入监控权限"))
                    .buttonStyle(SettingsActionStyle(prominent: hasAccess))
            }
            Button(tr("打开系统设置")) { appState.openInputMonitoringSettingsFromGuide() }
                .accessibilityLabel(tr("打开输入监控设置"))
        }
        Button(tr("刷新快捷键注册")) { hotkeyManager.refreshRegistration() }
    }

    private var inputMonitoringTint: Color {
        switch appState.inputMonitoringPermissionStatus {
        case .granted:
            return .settingsAccent
        case .denied:
            return .orange
        case .unknown:
            return hotkeyManager.requiresFnEventTap ? .settingsMuted : .secondary
        }
    }
}

private struct GeneralWorkflowDetailView: View {
    @EnvironmentObject private var autoSelectionManager: AutoSelectionManager
    @EnvironmentObject private var resultHandlingManager: ResultHandlingManager
    @AppStorage(PreferenceKeys.useParallelServiceRace) private var useParallelServiceRace = false
    @AppStorage(PreferenceKeys.parallelServiceMaxConcurrency) private var parallelServiceMaxConcurrency = 2

    var body: some View {
        SettingsForm {
            SettingsGroup(tr("动作面板")) {
                ActionPaletteShortcutRow()
                Text(tr("在任意应用中搜索动作，或输入文字后再处理。清除组合键可停用。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SettingsGroup(tr("无选区时自动选中")) {
                SettingsPicker(tr("默认行为"), selection: $autoSelectionManager.defaultMode) {
                    ForEach(AutoSelectionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Text(tr("没有选中文字时，可先自动选中当前行或段落，再执行快捷键对应的 Agent 或工作流。可在“应用”中为单个应用另行设置。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
            }

            SettingsGroup(tr("默认动作")) {
                SettingsPicker(tr("完成后默认动作"), selection: $resultHandlingManager.defaultMode) {
                    ForEach(AIResultHandlingMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            }

            SettingsGroup(tr("服务策略")) {
                SettingsToggle(tr("并发比较供应商结果"), isOn: $useParallelServiceRace)
                Divider()
                SettingsPicker(tr("最大并发数"), selection: $parallelServiceMaxConcurrency) {
                    Text("2").tag(2)
                    Text("3").tag(3)
                    Text("4").tag(4)
                }
                .disabled(!useParallelServiceRace)
                Text(tr("使用“仅浮窗显示”时，开启此选项会把同一份文字发给该 Agent 允许的多个已启用供应商。首个成功的回复将作为主结果。关闭此选项或使用自动写回时，会按优先级逐个尝试。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
                Text(tr("达到最大并发数后，其他供应商会排队等待。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
            }
        }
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
        SettingsForm {
            SettingsGroup(tr("窗口布局")) {
                SettingsPicker(tr("窗口位置"), selection: $resultWindowPositionMode) {
                    ForEach(ResultWindowPositionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode.rawValue)
                    }
                }
                Divider()
                SettingsToggle(tr("显示时自动置顶"), isOn: $pinResultWindowWhenDisplayed)
                Divider()
                SettingsPicker(tr("最大高度"), selection: $resultWindowMaxHeightPercentage) {
                    ForEach(ResultWindowMaxHeightOption.allCases) { option in
                        Text(option.displayName).tag(option.rawValue)
                    }
                }
                Divider()
                SettingsPicker(tr("操作按钮布局"), selection: $resultWindowActionLayout) {
                    ForEach(ResultWindowActionLayout.allCases) { layout in
                        Text(layout.displayName).tag(layout.rawValue)
                    }
                }

                Text((ResultWindowActionLayout(rawValue: resultWindowActionLayout) ?? .followMouse).descriptionText)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SettingsGroup(tr("键盘操作")) {
                HStack(spacing: 12) {
                    Text(tr("无需授权或配置供应商。复制会更新剪贴板，追问和写回仅作演示。"))
                        .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button { exampleBlocked = !appState.tryResultKeyboard() } label: {
                        Label(tr("用示例试一试"), systemImage: "play.circle")
                    }
                    .buttonStyle(SettingsActionStyle())
                    .fixedSize()
                    .disabled(appState.isProcessing)
                }
                if exampleBlocked {
                    Text(tr("请先结束当前任务并关闭已有结果窗口。"))
                        .font(.callout).foregroundStyle(.orange)
                }
                Divider()
                SettingsToggle(tr("键盘优先"), isOn: $keyboardFirst)
                Text(tr("用快捷键调用 Agent 或工作流时，选取文字后立即聚焦浮窗。关闭时可继续在原应用输入。"))
                    .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                Divider()
                ResultFocusShortcutRow()
                Divider()
                ResultKeyBindingRows()
                Text(tr("按住 ⌘ 查看提示。Tab 选择，空格执行，/ 追问。⌥↑↓ 浏览不同结果，空格采用。Esc 收起追问或退出浮窗，置顶时保留窗口。"))
                    .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
            }

            SettingsGroup(tr("服务分组")) {
                SettingsToggle(tr("默认展开服务分组"), isOn: $resultWindowExpandGroupsByDefault)
                Text(resultWindowExpandGroupsByDefault
                     ? tr("结果页默认展开各服务正文，主结果会固定置顶。")
                     : tr("结果页默认仅展示各服务标题行，点击后再展开正文，主结果仍固定置顶。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
            }

            SettingsGroup(tr("自动关闭")) {
                HStack {
                    Stepper(value: $resultFloatingDisplayDuration, in: 0 ... 30, step: 1) {
                        Text(tr("结果浮窗显示时长"))
                    }
                    Spacer()
                    Text(resultFloatingDisplayDuration <= 0 ? tr("手动关闭") : tr("\(Int(resultFloatingDisplayDuration)) 秒"))
                        .foregroundStyle(Color.settingsMuted)
                }
                Button(tr("重置窗口位置与大小")) {
                    FloatingPanel.shared.resetResultWindowFrame()
                }
            }

            SettingsGroup(tr("说明")) {
                Text(tr("结果窗口支持显示在鼠标右侧、鼠标附近、屏幕右侧、屏幕中央或记住上次位置。0 秒表示不自动消失；若窗口已置顶则不会自动关闭。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
            }
        }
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
        SettingsForm {
            SettingsGroup(tr("外观")) {
                SettingsPicker(tr("界面语言"), selection: $language) {
                    Text(tr("跟随系统")).tag(InterfaceLanguage.system.rawValue)
                    Text(verbatim: "English").tag(InterfaceLanguage.english.rawValue)
                    Text(verbatim: "简体中文").tag(InterfaceLanguage.simplifiedChinese.rawValue)
                }
                if language != InterfaceLanguage.selection.rawValue {
                    Text(tr("下次启动时生效。已保存的 Agent 名称、提示词和历史不会改变。"))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.settingsMuted)
                }
                Divider()
                AppearanceChoices(selection: $appearancePreference)
                    .padding(.vertical, 4)
                    .onChange(of: appearancePreference) { _ in
                        appState.applyAppearancePreference()
                    }
            }

            SettingsGroup(tr("菜单栏")) {
                Text(tr("单击星光图标搜索动作，按住并拖动使用扇形菜单。右键查看详情和历史趋势。"))
                    .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                SettingsToggle(tr("显示 Agent 图标"), isOn: $showAgentIcons)
                Text(tr("关闭后，菜单中的 Agent 仅显示名称。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
                Divider()
                SettingsPicker(tr("默认时间范围"), selection: $statusMenuTrendRange) {
                    ForEach(StatusMenuTrendRange.allCases) { range in
                        Text(range.title).tag(range.rawValue)
                    }
                }
                Divider()
                SettingsPicker(tr("默认趋势指标"), selection: $statusMenuTrendMetric) {
                    ForEach(StatusMenuTrendMetric.allCases) { metric in
                        Text(metric.title).tag(metric.rawValue)
                    }
                }
                Divider()
                SettingsPicker(tr("默认图表样式"), selection: $statusMenuChartStyle) {
                    ForEach(StatusMenuChartStyle.allCases) { style in
                        Text(style.title).tag(style.rawValue)
                    }
                }

                Text(tr("这些设置会直接影响菜单栏面板中的 Agent 显示方式与历史趋势默认展示。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
            }
        }
    }
}

/// The same window drawing is resolved in both appearances. The split
/// preview represents switching automatically with macOS.
private struct AppearanceChoices: View {
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 16) {
            choice(.system, title: tr("跟随系统"))
            choice(.light, title: tr("浅色"))
            choice(.dark, title: tr("深色"))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("界面外观"))
    }

    private func choice(_ option: AppearancePreference, title: String) -> some View {
        let selected = option.rawValue == selection
        let outline = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Button { selection = option.rawValue } label: {
            VStack(spacing: 8) {
                ZStack {
                    thumbnail.environment(\.colorScheme, option == .dark ? .dark : .light)
                    if option == .system {
                        thumbnail.environment(\.colorScheme, .dark)
                            .mask(Rectangle().scaleEffect(x: 0.5, anchor: .trailing))
                    }
                }
                .frame(height: 76)
                .clipShape(outline)
                .overlay(outline.strokeBorder(selected ? Color.settingsAccent : .settingsLine,
                                               lineWidth: selected ? 2 : 1))
                .accessibilityHidden(true)
                HStack(spacing: 5) {
                    if selected { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                    Text(title)
                }
                .foregroundStyle(selected ? Color.settingsAccent : .primary)
                .font(.system(size: 13, weight: .medium))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var thumbnail: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 2) {
                    ForEach(0..<3) { _ in Circle().frame(width: 4, height: 4) }
                }
                .foregroundStyle(Color.settingsMuted.opacity(0.5))
                Capsule().fill(Color.settingsAccent).frame(width: 34, height: 5)
                Capsule().fill(Color.settingsMuted.opacity(0.35)).frame(width: 25, height: 4)
                Capsule().fill(Color.settingsMuted.opacity(0.35)).frame(width: 31, height: 4)
                Spacer(minLength: 0)
            }
            .padding(.top, 4)
            VStack(spacing: 5) {
                ForEach(0..<2) { i in
                    HStack {
                        Capsule().fill(Color.settingsMuted.opacity(0.4)).frame(width: 32, height: 4)
                        Spacer(minLength: 0)
                        Capsule().fill(i == 0 ? Color.settingsAccent : .settingsLine).frame(width: 15, height: 8)
                    }
                    .padding(.horizontal, 8)
                    .frame(maxHeight: .infinity)
                    .background(Color.settingsSurface, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .padding(5)
            .background(Color.settingsCanvas, in: RoundedRectangle(cornerRadius: 6))
        }
        .padding(8)
        .background(Color.settingsSidebar)
    }
}
