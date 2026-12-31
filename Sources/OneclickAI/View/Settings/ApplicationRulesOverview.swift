import AppKit
import SwiftUI

/// Owned by the Applications tab so a trip to the editor keeps the search
/// and disclosure state. Only the list observes typing and cursor movement.
@MainActor
final class ApplicationRuleBrowsing: ObservableObject {
    @Published var query = ""
    @Published var cursor: String?
    @Published var showInherited: Bool?
}

struct ApplicationRulesOverview: View {
    let browsing: ApplicationRuleBrowsing
    @EnvironmentObject private var apps: ManagedApplicationsStore
    @EnvironmentObject private var agents: AIAgentManager
    @EnvironmentObject private var workflows: CustomWorkflowManager
    @EnvironmentObject private var keys: HotkeyManager
    @EnvironmentObject private var selection: AutoSelectionManager
    @EnvironmentObject private var results: ResultHandlingManager

    let add: () -> Void
    let clear: () -> Void
    let open: (KnownApplicationPreset) -> Void
    let remove: (KnownApplicationPreset) -> Void

    var body: some View {
        let rows = ApplicationRuleSummary.summaries(for: apps.managedApplications, agents: agents.agents,
                                                    workflows: workflows.workflows, keys: keys,
                                                    selection: selection, results: results)
        ApplicationRuleList(browsing: browsing, rows: rows, add: add, clear: clear, open: open, remove: remove)
    }
}

struct ApplicationRuleList: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var selection: AutoSelectionManager
    @EnvironmentObject private var results: ResultHandlingManager
    @ObservedObject var browsing: ApplicationRuleBrowsing
    @ViewState private var focusRequest = 0

    let rows: [ApplicationRuleSummary]
    let add: () -> Void
    let clear: () -> Void
    let open: (KnownApplicationPreset) -> Void
    let remove: (KnownApplicationPreset) -> Void

    var body: some View {
        let query = browsing.query
        let groups = ApplicationRuleGroups(rows, search: query, showInherited: browsing.showInherited)
        let current = groups.highlighted(browsing.cursor)
        let highlight = groups.filtering ? current?.id : groups.visible.first { $0.id == browsing.cursor }?.id
        VStack(spacing: 0) {
            SettingsPageHeader(.applications) {
                if !rows.isEmpty {
                    SettingsQueryField(
                        placeholder: tr("搜索应用或动作"),
                        changed: { browsing.query = $0; browsing.cursor = nil },
                        move: { browsing.cursor = groups.highlighted(current?.id, movingBy: $0)?.id },
                        submit: { if let current { open(current.application) } },
                        cancel: { browsing.query = ""; browsing.cursor = nil },
                        value: query, focusRequest: focusRequest
                    )
                    .frame(width: 250, height: SettingsFieldMetrics.height)
                    .overlay(alignment: .trailing) {
                        Button("⌘F") { focusRequest += 1 }
                            .buttonStyle(.plain).keyboardShortcut("f", modifiers: .command)
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.settingsMuted)
                            .padding(.trailing, 12).opacity(query.isEmpty ? 1 : 0)
                            .allowsHitTesting(query.isEmpty)
                            .accessibilityLabel(tr("在列表中查找"))
                    }
                }
                Button(action: add) { Label(tr("添加应用"), systemImage: "plus") }
                    .buttonStyle(SettingsActionStyle(prominent: true))
                if !rows.isEmpty {
                    Menu {
                        Button(tr("清空应用规则"), role: .destructive, action: clear)
                    } label: {
                        Label(tr("更多"), systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                    }
                    .menuStyle(.button).menuIndicator(.hidden)
                    .fixedSize().help(tr("更多"))
                }
            }

            if rows.isEmpty {
                SettingsEmptyStateView(
                    title: tr("暂无应用规则"), systemImage: "app.dashed",
                    message: tr("全局快捷键仍然可用。需要为某个应用单独设置快捷键、选区或结果处理方式时，再添加应用。")
                )
            } else if groups.custom.isEmpty && groups.inherited.isEmpty {
                SettingsEmptyStateView(title: tr("没有匹配的应用"), systemImage: "magnifyingglass",
                                       message: tr("请尝试调整搜索关键词。"))
            } else {
                list(groups, highlight: highlight)
            }
        }
        .onChange(of: rows.isEmpty) { empty in
            if empty { browsing.query = ""; browsing.cursor = nil; browsing.showInherited = nil }
        }
    }

    private var globalDefaults: some View {
        HStack(spacing: 12) {
            Label(tr("全局默认"), systemImage: "gearshape")
                .font(.system(size: 14, weight: .semibold)).fixedSize()
            Text(selection.defaultMode.displayName + "  ·  " + results.defaultMode.displayName)
                .foregroundStyle(Color.settingsMuted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                state.generalSection = .workflow
                state.selectedSettingsTab = .general
            } label: {
                HStack(spacing: 6) {
                    Text(tr("编辑默认处理"))
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.settingsAccent).fixedSize()
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 14))
    }

    private func list(_ groups: ApplicationRuleGroups, highlight: String?) -> some View {
        GeometryReader { proxy in
            // Deduct page and cell padding, four gaps and the trailing chevron.
            let width = max(0, proxy.size.width - 48 - 36 - 40 - 16)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 30) {
                        globalDefaults
                        if !groups.custom.isEmpty {
                            VStack(alignment: .leading, spacing: 13) {
                                heading(tr("有专属规则"), count: groups.custom.count)
                                table(groups.custom, width: width, highlight: highlight)
                            }
                        }
                        if !groups.inherited.isEmpty {
                            VStack(alignment: .leading, spacing: 13) {
                                inheritedHeader(groups)
                                if groups.expanded {
                                    table(groups.inherited, width: width, highlight: highlight)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 24).padding(.vertical, 24)
                }
                .onAppear { if let highlight { scroll.scrollTo(highlight) } }
                .onChange(of: highlight) { id in
                    if let id { scroll.scrollTo(id) }
                }
            }
        }
    }

    private func heading(_ title: String, count: Int) -> some View {
        Text(title + "  \(count)")
            .font(.system(size: 17, weight: .semibold).monospacedDigit())
            .accessibilityAddTraits(.isHeader)
    }

    private func inheritedHeader(_ groups: ApplicationRuleGroups) -> some View {
        HStack(spacing: 14) {
            if groups.filtering {
                heading(tr("仅跟随全局"), count: groups.inherited.count)
            } else {
                Button {
                    browsing.showInherited = !groups.expanded
                    browsing.cursor = nil
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: groups.expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.settingsMuted)
                            .frame(width: 14)
                        heading(tr("仅跟随全局"), count: groups.inherited.count)
                    }
                    .frame(minHeight: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(groups.expanded ? tr("已展开") : tr("已收起"))
            }
            Text(tr("已添加，未单独设置"))
                .font(.system(size: 13)).foregroundStyle(Color.settingsMuted)
        }
    }

    private func table(_ items: [ApplicationRuleSummary], width: CGFloat, highlight: String?) -> some View {
        LazyVStack(spacing: 0) {
            RuleColumns(width: width, app: Text(tr("应用")), shortcuts: Text(tr("快捷键与动作")),
                        selection: Text(tr("无选区时")), completion: Text(tr("默认完成动作")), header: true)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.settingsMuted)
                .frame(minHeight: 44)
            ForEach(items) { item in
                VStack(spacing: 0) {
                    Color.settingsLine.frame(height: 1).padding(.horizontal, 18)
                    ApplicationRuleRow(item: item, width: width, highlighted: highlight == item.id) {
                        browsing.cursor = item.id
                        open(item.application)
                    }
                    .contextMenu {
                        Button(tr("移除应用设置"), role: .destructive) { remove(item.application) }
                    }
                }
                .id(item.id)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .settingsSurface()
    }
}

private struct RuleColumns<App: View, Shortcuts: View, Selection: View, Completion: View>: View {
    let width: CGFloat
    let app: App
    let shortcuts: Shortcuts
    let selection: Selection
    let completion: Completion
    var header = false

    var body: some View {
        HStack(spacing: 10) {
            app.frame(width: width * 0.29, alignment: .leading)
            shortcuts.frame(width: width * 0.30, alignment: .leading)
            selection.frame(width: width * 0.18, alignment: .leading)
            completion.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.settingsMuted)
                .frame(width: 16).opacity(header ? 0 : 1).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 18)
    }
}

private struct ApplicationRuleRow: View {
    let item: ApplicationRuleSummary
    let width: CGFloat
    let highlighted: Bool
    let open: () -> Void
    @ViewState private var hovered = false
    @ViewState private var icon: NSImage?

    var body: some View {
        Button(action: open) {
            RuleColumns(width: width, app: identity, shortcuts: shortcuts,
                        selection: value(item.selection?.displayName), completion: value(item.completion?.displayName))
                .font(.system(size: width < 640 ? 14 : 15))
                .padding(.vertical, 12)
                .frame(minHeight: width < 640 ? 62 : 76)
                .background(highlighted ? Color.settingsSelection : Color.primary.opacity(hovered ? 0.045 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(highlighted ? .isSelected : [])
        .onHover { hovered = $0 }
        .help(item.application.id)
        .task(id: item.id) {
            guard icon == nil, !Task.isCancelled,
                  let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.id) else { return }
            icon = NSWorkspace.shared.icon(forFile: url.path)
        }
    }

    private var identity: some View {
        HStack(spacing: width < 640 ? 8 : 12) {
            Group {
                if let icon { Image(nsImage: icon).resizable() }
                else { SettingsApplicationMonogram(name: item.application.displayName) }
            }
            .frame(width: width < 640 ? 32 : 46, height: width < 640 ? 32 : 46)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.application.displayName).font(.system(size: width < 640 ? 16 : 17, weight: .semibold))
                if let name = item.preferred {
                    Text(tr("菜单栏首选 · \(name)")).font(.system(size: width < 640 ? 12 : 13)).foregroundStyle(Color.settingsMuted)
                }
            }
        }
    }

    private func value(_ text: String?) -> some View {
        Text(text ?? (InterfaceLanguage.current == .english ? "Inherited" : tr("跟随全局"))).foregroundStyle(text == nil ? Color.settingsMuted : .primary)
    }

    @ViewBuilder private var shortcuts: some View {
        if item.shortcuts.isEmpty {
            value(nil)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(item.shortcuts.indices, id: \.self) { index in
                    let shortcut = item.shortcuts[index]
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let key = shortcut.key {
                            Text(key)
                                .font(.system(size: 13, weight: .medium))
                                .padding(.horizontal, 6).padding(.vertical, 3)
                                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 5))
                                .fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(shortcut.label)
                                .foregroundStyle(shortcut.key == nil ? Color.settingsMuted : .primary)
                            if shortcut.workflow {
                                Text(InterfaceLanguage.current == .english ? "Workflow" : tr("工作流")).font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                            }
                        }
                    }
                }
            }
        }
    }
}
