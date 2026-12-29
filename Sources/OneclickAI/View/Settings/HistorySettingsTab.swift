import SwiftUI

struct HistorySettingsTab: View {
    @EnvironmentObject private var historyStore: HistoryStore
    @ViewState private var selectedHistoryID: UUID?
    @ViewState private var searchText = ""
    @ViewState private var matches: HistorySearch?
    @ViewState private var confirmClear = false

    private var query: HistorySearch.Query {
        .init(searchText, revision: historyStore.revision)
    }

    private var searching: Bool {
        !query.text.isEmpty && matches?.query != query
    }

    private var selected: HistoryRecord? {
        guard let selectedHistoryID else { return nil }
        return visible.first { $0.id == selectedHistoryID }
    }

    private var visible: [HistoryRecord] {
        query.visibleRows(in: historyStore.items, matching: matches)
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsPageHeader(.history) {
                if historyStore.isDamaged || !historyStore.items.isEmpty {
                    if !historyStore.isDamaged {
                        Button(role: .destructive, action: removeSelectedHistory) {
                            Label(tr("删除"), systemImage: "trash")
                        }
                        .disabled(selected == nil || searching)
                    }
                    clearButton
                    Divider().frame(height: 18)
                }
                Toggle(tr("保存本机历史"), isOn: $historyStore.isRecording)
                    .toggleStyle(.switch)
                    .tint(Color.settingsAccent)
                    .disabled(historyStore.isDamaged)
                    .help(tr("切换本机历史记录，不影响已有内容"))
            }

            if historyStore.saveFailed {
                HStack(spacing: 12) {
                    Label(tr("最近的更改尚未保存。本机仍保留上次保存的历史。"), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button(tr("重试保存")) { historyStore.flushPendingWrites() }
                        .buttonStyle(SettingsActionStyle())
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
            }

            if historyStore.isDamaged {
                SettingsEmptyStateView(title: tr("无法读取本机历史，已暂停记录。"),
                                       systemImage: "exclamationmark.triangle",
                                       message: tr("原数据仍在本机。请先检查备份和版本。清空全部会永久删除原记录。"))
            } else if historyStore.items.isEmpty {
                SettingsEmptyStateView(
                    title: tr("暂无历史记录"), systemImage: "clock.arrow.circlepath",
                    message: historyStore.isRecording
                        ? tr("通过其他应用选区成功运行的 Agent 和工作流会记录在这里。")
                        : tr("开启本机历史后，可在这里搜索选区和结果，并在菜单栏查看使用趋势。")
                )
                retentionNote.padding(.horizontal, 24).padding(.bottom, 20)
            } else {
                browser
            }
        }
        .task(id: query) { await filter(query) }
    }

    private var retentionNote: some View {
        Label(historyStore.isRecording
              ? tr("保存最近 100 条原文与结果。")
              : tr("不保存新记录。已有内容会保留，直至你手动删除。"),
              systemImage: "lock")
            .font(.system(size: 12))
            .foregroundStyle(Color.settingsMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var clearButton: some View {
        Button(tr("清空全部"), role: .destructive) { confirmClear = true }
            .alert(tr("永久删除全部历史记录？"), isPresented: $confirmClear) {
                Button(tr("清空全部"), role: .destructive) {
                    historyStore.clear()
                    searchText = ""
                    matches = nil
                    selectedHistoryID = nil
                }
                Button(tr("取消"), role: .cancel) {}
            }
    }

    private var browser: some View {
        let rows = visible
        return HSplitView {
            VStack(alignment: .leading, spacing: 10) {
                SettingsSidebarSearchField(
                    placeholder: tr("搜索应用、Agent、原文或结果"), text: $searchText
                )
                List(selection: $selectedHistoryID) {
                    ForEach(rows) { item in
                        HistoryRow(item: item, selected: selectedHistoryID == item.id)
                            .tag(item.id)
                    }
                }
                .scrollContentBackground(.hidden)
                retentionNote.padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)
            }
            .padding(.vertical, 20)
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .frame(minWidth: 248, idealWidth: 278, maxWidth: 316)

            Group {
                if searching {
                    ProgressView(tr("正在搜索历史记录…"))
                } else if rows.isEmpty {
                    SettingsEmptyStateView(title: tr("没有匹配的历史记录"), systemImage: "magnifyingglass",
                                           message: tr("请尝试调整搜索关键词。"))
                } else if let selected {
                    HistoryRecordDetailView(item: selected, onDelete: removeSelectedHistory)
                        .id(selected.id)
                } else {
                    SettingsEmptyStateView(
                        title: tr("请选择历史记录"), systemImage: "sidebar.left",
                        message: tr("左侧选择一条历史记录后，可在右侧查看完整输出、来源文本、服务信息和处理说明。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func filter(_ requested: HistorySearch.Query) async {
        guard !Task.isCancelled, requested == query else { return }
        if requested.text.isEmpty {
            matches = nil
        } else if matches?.query != requested {
            do {
                let result = try await HistorySearch.find(requested, in: historyStore.items, whileTyping: true)
                guard !Task.isCancelled, requested == query else { return }
                matches = result
            } catch { return }
        }
        let rows = visible
        if !rows.contains(where: { $0.id == selectedHistoryID }) { selectedHistoryID = rows.first?.id }
    }

    // A delayed click must never delete a newly selected or hidden entry.
    private var removeSelectedHistory: () -> Void {
        let id = selectedHistoryID
        return { [self] in
            guard let selected, selected.id == id else { return }
            historyStore.delete(selected)
            selectedHistoryID = visible.first?.id
            if historyStore.items.isEmpty { searchText = "" }
        }
    }
}

private struct HistoryRow: View {
    let item: HistoryRecord
    let selected: Bool

    var body: some View {
        SettingsSidebarSelectableContainer(isSelected: selected) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(item.agentName + " · " + item.applicationName)
                        .font(.headline).lineLimit(1)
                    Spacer()
                    Text(item.createdAt.formatted(date: .numeric, time: .shortened))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(HistoryRecord.excerpt(item.sourceText))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Text(HistoryRecord.excerpt(item.outputText))
                    .font(.callout).lineLimit(2)
            }
            .padding(.vertical, 2)
        }
    }
}

private struct HistoryRecordDetailView: View {
    let item: HistoryRecord
    let onDelete: () -> Void
    @ViewState private var copied: Part?
    @ViewState private var copyFailed = false
    @ViewState private var showDetails = false

    enum Part { case source, output }

    var body: some View {
        SettingsForm {
            SettingsGroup {
                DisclosureGroup(isExpanded: $showDetails) {
                    VStack(alignment: .leading, spacing: 10) {
                        Divider()
                        LabeledContent(tr("时间")) { Text(item.createdAt.formatted(date: .abbreviated, time: .standard)) }
                        LabeledContent(tr("应用名称")) { Text(item.applicationName) }
                        LabeledContent("Bundle Identifier") {
                            Text(item.bundleIdentifier).textSelection(.enabled).multilineTextAlignment(.trailing)
                        }
                        LabeledContent("Agent") { Text(item.agentName) }
                        LabeledContent(tr("所选供应商")) { Text(item.serviceName) }
                        LabeledContent(tr("语言")) { Text(item.detectedLanguage) }
                        LabeledContent(tr("已确认自动写回")) { Text(item.autoApplied ? tr("是") : tr("否")) }
                        if !item.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            LabeledContent(tr("备注")) { Text(item.notes).multilineTextAlignment(.trailing) }
                        }
                    }
                    .font(.system(size: 12))
                    .padding(.top, 8)
                } label: {
                    HStack {
                        Text(item.agentName).font(.headline).lineLimit(1)
                        Text(item.serviceName).foregroundStyle(Color.settingsMuted).lineLimit(1)
                        Spacer()
                        Text(item.createdAt.formatted(date: .numeric, time: .shortened))
                            .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    }
                }
                .help(tr("记录信息"))
            }
            textSection(.output)
            textSection(.source)
            Button(tr("删除这条记录"), role: .destructive, action: onDelete)
                .buttonStyle(SettingsActionStyle())
        }
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = nil }
        }
        .alert(tr("无法复制到剪贴板，请重试。"), isPresented: $copyFailed) { Button(tr("好"), role: .cancel) {} }
    }

    private func textSection(_ part: Part) -> some View {
        let output = part == .output
        let label = output ? tr("结果") : tr("原文")
        let value = output ? item.outputText : item.sourceText
        return SettingsGroup {
            NativeTextPane(text: value, monospaced: false, label: label, pointSize: 14,
                           inset: NSSize(width: 0, height: 5))
                .frame(height: output ? 130 : 100)
        } header: {
            HStack {
                Text(label)
                Spacer()
                Button {
                    if PasteboardManager.shared.copy(value) { copied = part }
                    else { copyFailed = true }
                } label: {
                    Label(copied == part ? tr("已复制") : (output ? tr("复制结果") : tr("复制原文")),
                          systemImage: copied == part ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionStyle())
                .disabled(value.isEmpty)
            }
        }
    }
}
