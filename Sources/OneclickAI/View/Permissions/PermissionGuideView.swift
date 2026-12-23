import SwiftUI

struct PermissionGuideView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @ViewState private var showInputMonitoringDetails = false

    var body: some View {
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
            Text(tr("完成 OneclickAI 权限设置"))
                .font(.title2.weight(.semibold))

            Text(tr("为了读取选中文本并在处理完成后自动写回，请先完成以下系统授权。授权后点击\"重新检查\"。"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var accessibilityCard: some View {
        PermissionRequirementCard(
            title: tr("辅助功能"),
            message: tr("用于读取当前焦点应用的选中文本、定位选区位置，并在处理完成后自动回填或增添结果。"),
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
            message: tr("如果你把某条 Agent 快捷键设置成 Fn 单键，部分 macOS 设备需要此权限。"),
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
                Button(tr("打开设置页")) {
                    appState.openSettings(.general)
                }
                .buttonStyle(.bordered)

                Spacer()

                Button(tr("稍后")) {
                    PermissionGuideWindowController.shared.close()
                }
                .buttonStyle(.plain)

                Button(tr("重新检查")) {
                    appState.recheckPermissionsFromGuide()
                }
                .buttonStyle(.borderedProminent)
            }
        }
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
