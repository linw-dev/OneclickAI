import SwiftUI

struct SoftwareUpdateSettings: View {
    @ObservedObject private var updates = SoftwareUpdates.shared
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().frame(width: 54, height: 54).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("OneclickAI").font(.title2.weight(.semibold))
                        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                            Text(tr("当前版本 \(version)")).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if updates.state == .ready {
                        Button(updates.availableVersion == nil ? tr("检查更新…") : tr("查看更新…")) {
                            updates.check()
                        }
                        .buttonStyle(SettingsActionStyle(prominent: true))
                        .disabled(!updates.canCheck || appState.isProcessing)
                    }
                }
                switch updates.state {
                case .ready:
                    if appState.isProcessing {
                        Text(tr("当前动作完成后即可检查更新。"))
                    } else if let version = updates.availableVersion {
                        Label(tr("发现新版本 \(version)"), systemImage: "arrow.down.circle.fill")
                            .foregroundStyle(Color.settingsAccent)
                    } else if let date = updates.lastCheck {
                        Text(tr("上次检查 \(date.formatted(date: .abbreviated, time: .shortened))"))
                            .foregroundStyle(.secondary)
                    }
                    Divider()
                    Toggle(tr("自动检查更新"), isOn: Binding(
                        get: { updates.automatic }, set: { updates.setAutomatic($0) }
                    )).toggleStyle(.switch)
                    Text(tr("开启后，应用运行期间约每天向 GitHub 检查一次版本。有新版时，菜单栏星光旁会出现圆点。经你确认后才会下载和安装。"))
                        .foregroundStyle(.secondary)
                case .moveToApplications:
                    Text(tr("请将 OneclickAI 拖到「应用程序」，推出安装磁盘，再从「应用程序」打开以使用更新。"))
                case .failed:
                    Text(tr("更新服务未能启动。请重新打开应用，或从发布页获取新版。"))
                case .localBuild:
                    Text(tr("此构建未包含更新器。安装官方 DMG 版本后可在应用内更新。"))
                }
                Link(tr("查看 GitHub 发布记录"), destination: SoftwareUpdates.releases)
            }
            .font(.system(size: 13))
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
            .settingsSurface()
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
    }
}

/// The left-click launcher shows a compact reminder only when needed.
/// The right-click menu also provides a permanent manual check.
struct UpdateMenuButton: View {
    @ObservedObject private var updates = SoftwareUpdates.shared
    let reminderOnly: Bool

    var body: some View {
        if updates.state == .ready && (!reminderOnly || updates.availableVersion != nil) {
            let label = updates.availableVersion == nil ? tr("检查更新…") : tr("查看更新…")
            Button { updates.check() } label: {
                Label(label, systemImage: "arrow.down.circle")
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize()
                    .foregroundStyle(updates.availableVersion == nil ? Color.secondary : Color.settingsAccent)
            }
            .disabled(!updates.canCheck)
            .help(updates.availableVersion.map { tr("发现新版本 \($0)") } ?? label)
        }
    }
}
