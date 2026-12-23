import SwiftUI

struct HistorySettingsTab: View {
    @EnvironmentObject private var historyStore: HistoryStore
    @ViewState private var selectedHistoryID: UUID?
    @ViewState private var searchText = ""
    @ViewState private var hoveredHistoryID: UUID?
    @ViewState private var confirmClear = false

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                HStack(spacing: SettingsSidebarMetrics.controlRowSpacing) {
                    Button(tr("清空全部")) { confirmClear = true }
                        .disabled(historyStore.items.isEmpty)
                        .alert(tr("永久删除全部历史记录？"), isPresented: $confirmClear) {
                            Button(tr("清空全部"), role: .destructive) {
                                historyStore.clear()
                                selectedHistoryID = nil
                            }
                            Button(tr("取消"), role: .cancel) {}
                        }

                    Spacer()

                    Button(role: .destructive) {
                        removeSelectedHistory()
                    } label: {
                        Label(tr("删除"), systemImage: "trash")
                    }
                    .disabled(selectedHistory == nil)
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                VStack(alignment: .leading, spacing: 5) {
                    Toggle(tr("保存本机历史"), isOn: $historyStore.isRecording)
                        .toggleStyle(.switch)
                    Text(historyStore.isRecording
                         ? tr("保存最近 100 条原文与结果。工作台不记录。")
                         : tr("不保存新记录。已有内容会保留，直至你手动删除。"))
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                SettingsSidebarSearchField(
                    placeholder: tr("搜索应用、Agent、原文或结果"),
                    text: $searchText
                )

                List {
                    ForEach(filteredItems) { item in
                        SettingsSidebarSelectableContainer(
                            isSelected: selectedHistoryID == item.id,
                            isHovered: hoveredHistoryID == item.id
                        ) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("\(item.agentName) · \(item.applicationName)")
                                        .font(.headline)
                                    Spacer()
                                    Text(item.createdAt.formatted(date: .numeric, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(item.sourceText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                Text(item.outputText)
                                    .font(.callout)
                                    .lineLimit(2)
                            }
                            .padding(.vertical, 2)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedHistoryID = item.id
                        }
                        .onHover { hovering in
                            if hovering {
                                hoveredHistoryID = item.id
                            } else if hoveredHistoryID == item.id {
                                hoveredHistoryID = nil
                            }
                        }
                    }
                }
                .overlay {
                    if filteredItems.isEmpty {
                        SettingsEmptyStateView(
                            title: historyStore.items.isEmpty ? tr("暂无历史记录") : tr("没有匹配的历史记录"),
                            systemImage: historyStore.items.isEmpty ? "clock.arrow.circlepath" : "magnifyingglass",
                            message: historyStore.items.isEmpty
                                ? (historyStore.isRecording
                                   ? tr("通过其他应用选区成功运行的 Agent 和工作流会记录在这里。")
                                   : tr("开启本机历史后，可在这里搜索选区和结果，并在菜单栏查看使用趋势。"))
                                : tr("请尝试调整搜索关键词。")
                        )
                    }
                }
            }
            .frame(minWidth: 300, idealWidth: 320, maxWidth: 360)

            Group {
                if let selectedHistory {
                    HistoryRecordDetailView(
                        item: selectedHistory,
                        onCopySource: { copyToPasteboard(selectedHistory.sourceText) },
                        onCopyOutput: { copyToPasteboard(selectedHistory.outputText) },
                        onDelete: removeSelectedHistory
                    )
                } else {
                    SettingsEmptyStateView(
                        title: tr("请选择历史记录"),
                        systemImage: "sidebar.left",
                        message: tr("左侧选择一条历史记录后，可在右侧查看完整输出、来源文本、服务信息和处理说明。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            if selectedHistoryID == nil {
                selectedHistoryID = historyStore.items.first?.id
            }
        }
        .onChange(of: historyStore.items) { items in
            if items.contains(where: { $0.id == selectedHistoryID }) {
                return
            }
            selectedHistoryID = filteredItems.first?.id
        }
        .onChange(of: searchText) { _ in
            synchronizeSelectedHistory()
        }
    }

    private var filteredItems: [HistoryRecord] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return historyStore.items }
        return historyStore.items.filter { item in
            item.applicationName.localizedCaseInsensitiveContains(query) ||
            item.agentName.localizedCaseInsensitiveContains(query) ||
            item.serviceName.localizedCaseInsensitiveContains(query) ||
            item.sourceText.localizedCaseInsensitiveContains(query) ||
            item.outputText.localizedCaseInsensitiveContains(query) ||
            item.notes.localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedHistory: HistoryRecord? {
        guard let selectedHistoryID else { return nil }
        return historyStore.items.first(where: { $0.id == selectedHistoryID })
    }

    private func removeSelectedHistory() {
        guard let selectedHistory else { return }
        historyStore.delete(selectedHistory)
        selectedHistoryID = filteredItems.first?.id
    }

    private func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func synchronizeSelectedHistory() {
        guard filteredItems.contains(where: { $0.id == selectedHistoryID }) else {
            selectedHistoryID = filteredItems.first?.id
            return
        }
    }
}

private struct HistoryRecordDetailView: View {
    let item: HistoryRecord
    let onCopySource: () -> Void
    let onCopyOutput: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Form {
            Section(tr("记录信息")) {
                LabeledContent(tr("时间")) {
                    Text(item.createdAt.formatted(date: .abbreviated, time: .standard))
                }
                LabeledContent(tr("应用")) {
                    Text(item.applicationName)
                }
                LabeledContent("Bundle Identifier") {
                    Text(item.bundleIdentifier)
                        .textSelection(.enabled)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Agent") {
                    Text(item.agentName)
                }
                LabeledContent(tr("服务")) {
                    Text(item.serviceName)
                }
                LabeledContent(tr("语言")) {
                    Text(item.detectedLanguage)
                }
                LabeledContent(tr("自动写回")) {
                    Text(item.autoApplied ? tr("是") : tr("否"))
                }
                if !item.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    LabeledContent(tr("备注")) {
                        Text(item.notes)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }

            Section(tr("原文")) {
                ScrollView {
                    Text(item.sourceText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(minHeight: 120)

                HStack {
                    Spacer()
                    Button(tr("复制原文"), action: onCopySource)
                }
            }

            Section(tr("结果")) {
                ScrollView {
                    Text(item.outputText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(minHeight: 180)

                HStack {
                    Button(tr("复制结果"), action: onCopyOutput)
                    Spacer()
                    Button(tr("删除这条记录"), role: .destructive, action: onDelete)
                }
            }
        }
        .formStyle(.grouped)
    }
}
