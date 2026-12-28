import SwiftUI

struct PermissionGuideView: View {
    let firstLaunch: Bool
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @ViewState private var showInputMonitoringDetails = false

    var body: some View {
        if firstLaunch && !hotkeyManager.requiresFnEventTap {
            FirstLaunchPermissionView(
                request: appState.requestAccessibilityPermissionFromGuide,
                openSettings: appState.openAccessibilitySettingsFromGuide,
                recheck: appState.recheckPermissionsFromGuide,
                skip: PermissionGuideWindowController.shared.close
            )
        } else {
            detailedGuide
        }
    }

    private var detailedGuide: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            VStack(spacing: 12) {
                accessibilityCard

                if hotkeyManager.requiresFnEventTap {
                    inputMonitoringCard
                }
            }

            footer
        }
        .padding(20)
        .frame(width: 540)
        .background(.regularMaterial)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("在其他应用中使用 OneclickAI"))
                .font(.title2.weight(.semibold))

            Text(tr("工作台的本地工具无需联网或授权。通过 macOS 服务导入选区也无需授权。"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var accessibilityCard: some View {
        PermissionRequirementCard(
            title: tr("辅助功能"),
            message: tr("通过菜单栏或快捷键读取其他应用的选区并定位浮窗。按你的设置或操作，可替换选区或追加结果。"),
            statusText: appState.hasAccessibilityPermission ? tr("已授权") : tr("未授权"),
            statusSystemImage: appState.hasAccessibilityPermission ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
            statusTint: appState.hasAccessibilityPermission ? .green : .orange,
            primaryActionTitle: tr("请求权限"),
            primaryAction: {
                appState.requestAccessibilityPermissionFromGuide()
            },
            secondaryActionTitle: tr("打开系统设置"),
            secondaryAction: {
                appState.openAccessibilitySettingsFromGuide()
            }
        )
    }

    private var inputMonitoringCard: some View {
        PermissionRequirementCard(
            title: tr("监控键盘输入"),
            message: tr("部分 Mac 需要此权限才能用 Fn 单键触发 Agent 或工作流。"),
            detailMessage: showInputMonitoringDetails ? tr("如果点击\"请求权限\"后系统没有弹框，OneclickAI 会自动带你打开系统设置，请手动勾选授权。") : nil,
            showDetailsButton: !showInputMonitoringDetails,
            onToggleDetails: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showInputMonitoringDetails.toggle()
                }
            },
            statusText: inputMonitoringStatusText,
            statusSystemImage: inputMonitoringStatusSystemImage,
            statusTint: inputMonitoringStatusTint,
            primaryActionTitle: tr("请求权限"),
            primaryAction: {
                appState.requestInputMonitoringPermissionFromGuide()
            },
            secondaryActionTitle: tr("打开系统设置"),
            secondaryAction: {
                appState.openInputMonitoringSettingsFromGuide()
            }
        )
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("提示：加入权限列表后，部分系统需要重新聚焦目标应用，极少数情况下需要重新启动 OneclickAI。"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button(tr("打开工作台")) { open(.workbench) }
                Button(tr("打开设置页")) { open(.general) }

                Spacer()

                Button(tr("稍后")) {
                    PermissionGuideWindowController.shared.close()
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)

                Button(tr("重新检查")) {
                    appState.recheckPermissionsFromGuide()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func open(_ tab: SettingsTab) {
        PermissionGuideWindowController.shared.close()
        appState.openSettings(tab)
    }

    private var inputMonitoringStatusText: String {
        switch appState.inputMonitoringPermissionStatus {
        case .granted:
            return hotkeyManager.isFnEventTapEnabled ? tr("已授权") : tr("已授权，正在重试监听")
        case .denied:
            return tr("未授权")
        case .unknown:
            return hotkeyManager.isFnEventTapEnabled ? tr("可用") : tr("待确认")
        }
    }

    private var inputMonitoringStatusSystemImage: String {
        switch appState.inputMonitoringPermissionStatus {
        case .granted:
            return "checkmark.shield.fill"
        case .denied:
            return "exclamationmark.shield.fill"
        case .unknown:
            return hotkeyManager.isFnEventTapEnabled ? "checkmark.shield" : "questionmark.shield"
        }
    }

    private var inputMonitoringStatusTint: Color {
        switch appState.inputMonitoringPermissionStatus {
        case .granted:
            return .green
        case .denied:
            return .orange
        case .unknown:
            return hotkeyManager.isFnEventTapEnabled ? .secondary : .yellow
        }
    }
}

struct FirstLaunchPermissionView: View {
    let request: () -> Void
    let openSettings: () -> Void
    let recheck: () -> Void
    let skip: () -> Void

    private enum Step { case welcome, requested, checked }
    @ViewState private var step = Step.welcome

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: "accessibility")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(step == .welcome ? tr("在其他应用中使用 OneclickAI") : tr("在「辅助功能」中开启 OneclickAI"))
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
            }

            if step == .welcome {
                Text(tr("授予辅助功能权限后，你可以通过菜单栏或快捷键读取其他应用中的选中文字，并将处理结果写回原处。"))
                note(tr("本地工具和草稿对比无需授权。稍后可在「通用 → 权限与状态」中开启。"))
            } else {
                Text(tr("前往「系统设置 → 隐私与安全性 → 辅助功能」，打开 OneclickAI 旁的开关。返回后会自动检查权限。"))
                note(step == .checked
                    ? tr("尚未检测到授权。如果开关已打开，请退出并重新打开 OneclickAI。")
                    : tr("如果列表中没有 OneclickAI，点「+」从「应用程序」中添加。"))
            }

            HStack(spacing: 10) {
                Button(tr("暂时跳过"), action: skip)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if step == .welcome {
                    Button(tr("请求辅助功能权限")) {
                        step = .requested
                        request()
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button(tr("重新检查")) {
                        step = .checked
                        recheck()
                    }
                    Button(tr("打开系统设置"), action: openSettings)
                        .buttonStyle(.borderedProminent)
                }
            }
            .controlSize(.large)
        }
        .frame(width: 448, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(Color.primary.opacity(0.8))
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .padding(12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct PermissionRequirementCard: View {
    let title: String
    let message: String
    var detailMessage: String? = nil
    var showDetailsButton: Bool = false
    var onToggleDetails: (() -> Void)? = nil
    let statusText: String
    let statusSystemImage: String
    let statusTint: Color
    let primaryActionTitle: String
    let primaryAction: () -> Void
    let secondaryActionTitle: String
    let secondaryAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let detailMessage {
                        Text(detailMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    }

                    if showDetailsButton, let onToggleDetails {
                        Button {
                            onToggleDetails()
                        } label: {
                            Text(tr("了解更多"))
                                .font(.caption)
                                .foregroundStyle(.tint)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                    }
                }

                Spacer(minLength: 12)

                Label(statusText, systemImage: statusSystemImage)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(statusTint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(statusTint.opacity(0.12))
                    )
            }

            HStack(spacing: 10) {
                Button(primaryActionTitle, action: primaryAction)
                    .buttonStyle(.borderedProminent)

                Button(secondaryActionTitle, action: secondaryAction)
                    .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
        )
    }
}
