import SwiftUI

struct GeneralResultWindowDetailView: View {
    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var resultWindowActionLayout = ResultWindowActionLayout.followMouse.rawValue
    @ViewState private var shortcutsExpanded = false
    @AppStorage(PreferenceKeys.resultKeyboardFirst) private var keyboardFirst = false
    @AppStorage(PreferenceKeys.resultFloatingDisplayDuration) private var resultFloatingDisplayDuration = 6.0
    @AppStorage(PreferenceKeys.resultWindowPositionMode) private var resultWindowPositionMode = ResultWindowPositionMode.mouseRight.rawValue
    @AppStorage(PreferenceKeys.pinResultWindowWhenDisplayed) private var pinResultWindowWhenDisplayed = false
    @AppStorage(PreferenceKeys.resultWindowMaxHeightPercentage) private var resultWindowMaxHeightPercentage = ResultWindowMaxHeightOption.percent60.rawValue
    @AppStorage(PreferenceKeys.resultWindowExpandGroupsByDefault) private var resultWindowExpandGroupsByDefault = true

    var body: some View {
        LiveSettingsLayout {
            LiveSettingsGroup(title: tr("窗口布局")) {
                SettingsPicker(tr("窗口位置"), selection: $resultWindowPositionMode) {
                    ForEach(ResultWindowPositionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode.rawValue)
                    }
                }
                Divider()
                SettingsPicker(tr("最大高度"), selection: $resultWindowMaxHeightPercentage) {
                    ForEach(ResultWindowMaxHeightOption.allCases) { option in
                        Text(option.displayName).tag(option.rawValue)
                    }
                }
                Divider()
                SettingsToggle(tr("显示时自动置顶"), isOn: $pinResultWindowWhenDisplayed)
            }
            LiveSettingsGroup(title: tr("操作按钮布局")) {
                HStack(spacing: 12) {
                    ForEach([ResultWindowActionLayout.followMouse, .leadingRail, .bottomBar]) { layout in
                        SettingsVisualChoice(title: layout.displayName, selected: resultWindowActionLayout == layout.rawValue,
                                             choose: { resultWindowActionLayout = layout.rawValue }) {
                            ResultLayoutThumbnail(layout: layout)
                        }
                        .help(layout.descriptionText)
                    }
                }
                .padding(.top, 3)
                Divider()
                let layout = ResultWindowActionLayout(rawValue: resultWindowActionLayout) ?? .followMouse
                Text(layout == .followMouse ? tr("按钮靠近唤起时的鼠标位置。") : layout.descriptionText)
                    .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            LiveSettingsGroup(title: tr("键盘操作")) {
                SettingsToggle(tr("键盘优先"), isOn: $keyboardFirst)
                    .help(tr("用快捷键调用 Agent 或工作流时，选取文字后立即聚焦浮窗。关闭时可继续在原应用输入。"))
                Divider()
                Button { shortcutsExpanded.toggle() } label: {
                    HStack {
                        Text(tr("快捷键设置"))
                        Spacer()
                        Image(systemName: shortcutsExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.settingsMuted)
                    }
                    .frame(minHeight: 27).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(shortcutsExpanded ? tr("已展开") : tr("已收起"))
                if shortcutsExpanded {
                    VStack(alignment: .leading, spacing: 10) {
                        ResultFocusShortcutRow()
                        Divider()
                        ResultKeyBindingRows()
                        Text(tr("按住 ⌘ 查看提示。Tab 选择，空格执行，/ 追问。⌥↑↓ 浏览不同结果，空格采用。Esc 收起追问或退出浮窗，置顶时保留窗口。"))
                            .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    }
                    .padding(.vertical, 6)
                }
            }

            LiveSettingsGroup(title: tr("服务分组")) {
                SettingsToggle(tr("默认展开服务分组"), isOn: $resultWindowExpandGroupsByDefault)
                Text(resultWindowExpandGroupsByDefault
                     ? tr("结果页默认展开各服务正文，主结果会固定置顶。")
                     : tr("结果页默认仅展示各服务标题行，点击后再展开正文，主结果仍固定置顶。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
            }

            LiveSettingsGroup(title: tr("自动关闭")) {
                HStack {
                    Stepper(value: $resultFloatingDisplayDuration, in: 0 ... 30, step: 1) {
                        Text(tr("结果浮窗显示时长"))
                    }
                    Spacer()
                    Text(resultFloatingDisplayDuration <= 0 ? tr("手动关闭") : tr("\(Int(resultFloatingDisplayDuration)) 秒"))
                        .foregroundStyle(Color.settingsMuted)
                }
                .disabled(pinResultWindowWhenDisplayed)
                if pinResultWindowWhenDisplayed {
                    Text(tr("置顶时不会自动关闭。"))
                        .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                }
                Button(tr("重置窗口位置与大小")) {
                    FloatingPanel.shared.resetResultWindowFrame()
                }
            }
        } preview: {
            ResultWindowLivePreview()
        }
    }
}

private struct ResultLayoutThumbnail: View {
    let layout: ResultWindowActionLayout

    var body: some View {
        let edge: Alignment = switch layout {
        case .leadingRail: .leading
        case .bottomBar: .bottom
        case .followMouse: .trailing
        }
        let stack = layout.usesSideRail ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 3))
        RoundedRectangle(cornerRadius: 7).fill(Color.settingsSurface)
            .shadow(color: .black.opacity(0.11), radius: 3, y: 1)
            .overlay(alignment: .topLeading) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(.tertiary)
                    .padding(.horizontal, 6).padding(.top, 1)
            }
            .overlay(alignment: edge) {
                stack {
                    ForEach(ResultDockAction.allCases, id: \.self) { _ in
                        Capsule().fill(Color.settingsAccent).frame(width: 14, height: 6)
                    }
                }
                .padding(7).padding(.top, 7)
            }
            .overlay(alignment: .bottomTrailing) {
                if layout == .followMouse {
                    Image(systemName: "cursorarrow").font(.system(size: 12)).offset(x: 2, y: 3)
                }
            }
            .padding(10)
            .background(Color.settingsSidebar)
    }
}
