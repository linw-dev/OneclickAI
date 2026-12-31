import AppKit
import KeyboardShortcuts
import SwiftUI

/// The editor binds to the same per-app assignments as the detailed request path.
/// The pane alongside it only ever receives a sample, never the user's selection.
struct ApplicationPreviewEditor: View {
    let application: KnownApplicationPreset
    let icon: NSImage?
    let preferredAgent: AIAgent?
    @Binding var preferred: UUID?
    @Binding var handling: AIResultHandlingAppOption
    let previewOpen: Bool
    let runNumber: Int
    let add: () -> Void
    let remove: () -> Void
    let inspect: (ApplicationRouteStation) -> Void

    @EnvironmentObject private var agents: AIAgentManager
    @EnvironmentObject private var services: AIServiceRegistry
    @EnvironmentObject private var hotkeys: HotkeyManager
    @EnvironmentObject private var results: ResultHandlingManager
    @EnvironmentObject private var appState: AppState
    @AppStorage(PreferenceKeys.resultWindowActionLayout) private var layout = ResultWindowActionLayout.followMouse.rawValue
    @AppStorage(PreferenceKeys.useParallelServiceRace) private var compare = false
    @AppStorage(PreferenceKeys.parallelServiceMaxConcurrency) private var concurrency = 2

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 575 || geometry.size.width < 770
            let gap: CGFloat = compact ? 15 : 22
            let available = geometry.size.width - gap * 3
            let width = min(438, (available * 0.45).rounded())
            HStack(alignment: .top, spacing: gap) {
                ScrollView {
                    VStack(alignment: .leading, spacing: compact ? 13 : 21) {
                        title(compact: compact)
                        rules(compact: compact)
                        ApplicationModeChoices(handling: $handling, globalMode: results.defaultMode, compact: compact)
                        if let override = preferredAgent?.outputMode {
                            Label(tr("首选动作已单独设置为「\(override.displayName)」，优先于应用规则。"), systemImage: "info.circle")
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        panelLayout(compact: compact)
                    }
                    .padding(1)
                    .frame(maxWidth: previewOpen ? .infinity : 540)
                    .frame(maxWidth: .infinity)
                }
                .frame(width: previewOpen ? width : nil)
                .scrollIndicators(.automatic)

                if previewOpen {
                    ApplicationSettingsPreview(application: application, icon: icon, runNumber: runNumber)
                }
            }
            .padding(.horizontal, gap)
            .padding(.bottom, gap)
            .padding(.top, compact ? 9 : 14)
        }
    }

    private func title(compact: Bool) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            Group {
                if let icon {
                    Image(nsImage: icon).resizable()
                } else {
                    SettingsApplicationMonogram(name: application.displayName)
                }
            }
            .frame(width: compact ? 50 : 67, height: compact ? 50 : 67)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                ApplicationSwitcher(application: application, appIcon: icon, large: true, add: add)
                Text(preferredAgent.map { tr("选中文字后，优先使用「\($0.name)」。") } ?? tr("未配置"))
                    .font(.system(size: compact ? 12 : 13)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            Menu {
                Button(tr("应用信息")) { inspect(.application) }
                Button(tr("无选区自动选中")) { inspect(.application) }
                if let preferredAgent {
                    Button(tr("编辑 Agent")) { appState.showSettingsAgent(preferredAgent.id, section: .profile) }
                }
                Divider()
                Button(tr("移除应用设置"), role: .destructive, action: remove)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(.background, in: Circle())
                    .overlay(Circle().strokeBorder(.primary.opacity(0.09)))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(tr("应用规则"))
        }
    }

    private var routeLabel: String {
        let route = ApplicationRoute(agent: preferredAgent, services: services.enabledServices,
                                     mode: preferredAgent?.outputMode ?? results.mode(for: application.routeTarget),
                                     compare: compare, maximumConcurrent: concurrency)
        guard let target = route.firstUsable ?? route.targets.first else { return tr("配置服务") }
        if route.targets.count > 1 { return tr("\(route.targets.count) 个供应商") }
        return [target.name, target.model].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var shortcutLabel: String {
        guard let item = hotkeys.effectiveAgentShortcuts(for: application).first(where: {
            $0.agentID == preferredAgent?.id
        }) else { return tr("设置快捷键") }
        return hotkeys.shortcutDescription(for: item)
    }

    private func rules(compact: Bool) -> some View {
        let height: CGFloat = compact ? 38 : 48
        return group {
            HStack(spacing: 8) {
                Text(tr("首选 Agent")).fixedSize()
                Spacer(minLength: 0)
                Menu {
                    Picker(tr("首选 Agent"), selection: $preferred) {
                        Text(tr("自动选择")).tag(nil as UUID?)
                        ForEach(agents.agents) { agent in
                            Text(agent.name.isEmpty ? tr("未命名 Agent") : agent.name).tag(Optional(agent.id))
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: agentSymbol)
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 22, height: 22).background(.blue.gradient, in: RoundedRectangle(cornerRadius: 6))
                        Text(preferredAgent?.name ?? tr("未配置")).lineLimit(1).truncationMode(.middle)
                    }
                }
                .menuStyle(.borderlessButton).fixedSize(horizontal: false, vertical: true)
                .disabled(agents.agents.isEmpty)
                .accessibilityLabel(tr("首选 Agent"))
                .help(preferred == nil ? tr("自动选择") : (preferredAgent?.name ?? ""))
            }
            .frame(minHeight: height)
            Divider()
            row(tr("供应商与模型"), value: routeLabel, height: height) { inspect(.provider) }
            Divider()
            if let agent = preferredAgent,
               hotkeys.globalAgentShortcut(for: agent.id) == nil {
                ApplicationQuickShortcut(application: application, agentID: agent.id, height: height,
                                         inspect: { inspect(.agent) })
                    .id(agent.id)
            } else {
                row(tr("快捷键"), value: shortcutLabel, height: height) { inspect(.agent) }
            }
        }
    }

    private var agentSymbol: String {
        switch preferredAgent?.id {
        case AIAgent.translateID: "character.bubble"
        case AIAgent.codeExplainID: "chevron.left.forwardslash.chevron.right"
        case AIAgent.polishID: "pencil"
        case AIAgent.summaryID: "text.alignleft"
        default: "sparkles"
        }
    }

    private func row(_ title: String, value: String, height: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).fixedSize()
                Spacer(minLength: 1)
                Text(value).lineLimit(1).minimumScaleFactor(0.83).truncationMode(.middle).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            .frame(minHeight: height).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(title + " · " + value)
    }

    private func panelLayout(compact: Bool) -> some View {
        VStack(spacing: compact ? 6 : 8) {
            HStack {
                Text(tr("结果窗口")).font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(tr("所有应用")).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
            group {
                HStack(spacing: 4) {
                    Text(tr("操作按钮布局")).fixedSize()
                    Spacer(minLength: 0)
                    Picker(tr("操作按钮布局"), selection: $layout) {
                        ForEach(ResultWindowActionLayout.allCases) { option in
                            Text(option.displayName).tag(option.rawValue)
                        }
                    }
                    .labelsHidden().pickerStyle(.menu).fixedSize()
                    .help((ResultWindowActionLayout(rawValue: layout) ?? .followMouse).descriptionText)
                }
                .frame(minHeight: compact ? 38 : 48)
            }
        }
    }

    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .font(.system(size: 13))
            .padding(.horizontal, 14)
            .background(Color.settingsSurface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.085)))
    }
}

/// A recorder needs a stable storage name even before the user presses a key.
/// Do not create a rule just by displaying this row or cancelling a recording.
private struct ApplicationQuickShortcut: View {
    let application: KnownApplicationPreset
    let agentID: UUID
    let height: CGFloat
    let inspect: () -> Void
    @EnvironmentObject private var hotkeys: HotkeyManager
    @ViewState private var pendingID = UUID()

    private var assignment: AgentShortcutAssignment {
        hotkeys.agentShortcuts(for: application).first { $0.agentID == agentID } ??
            AgentShortcutAssignment(id: pendingID, applicationName: application.displayName,
                                    bundleIdentifier: application.id, agentID: agentID)
    }

    var body: some View {
        let item = assignment
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Text(tr("快捷键")).fixedSize()
                Spacer(minLength: 1)
                if item.mode == .keyboardShortcut {
                    KeyboardShortcuts.Recorder(for: hotkeys.keyboardShortcutName(for: item)) { shortcut in
                        hotkeys.handleKeyboardShortcutRecorderChange(for: item, shortcut: shortcut)
                        if shortcut != nil, !hotkeys.hasShortcutConflict(for: item),
                           !hotkeys.agentShortcutAssignments.contains(where: { $0.id == item.id }) {
                            hotkeys.agentShortcutAssignments.append(item)
                        }
                    }
                    .id(item.id)
                    .frame(width: 144)
                } else {
                    Text(hotkeys.shortcutDescription(for: item)).foregroundStyle(.secondary)
                }
                Button(action: inspect) {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary).frame(width: 15, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("当前应用快捷键")).help(tr("当前应用快捷键"))
            }
            .frame(minHeight: height)
            if let message = hotkeys.shortcutConflictHint(for: item) {
                Text(message).foregroundStyle(.red).font(.callout)
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
            }
        }
    }
}
