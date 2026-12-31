import SwiftUI

struct ActionLibraryBackButton: View {
    @EnvironmentObject private var state: AppState
    var body: some View {
        Button { state.selectedSettingsTab = .actions } label: {
            Image(systemName: "chevron.left").font(.headline).frame(width: 26, height: 26)
                .background(Color.primary.opacity(0.065), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("返回动作库"))
        .help(tr("返回动作库"))
        .keyboardShortcut("[", modifiers: .command)
    }
}

struct ActionOutputPicker: View {
    @Binding var mode: AIResultHandlingMode?
    var body: some View {
        Picker(tr("完成后"), selection: $mode) {
            Text(tr("跟随应用规则")).tag(AIResultHandlingMode?.none)
            Divider()
            ForEach([AIResultHandlingMode.showFloatingPanel, .replaceSelection, .appendAfterSelection, .copyResult]) { option in
                Text(option.displayName).tag(Optional(option))
            }
        }
        .help(tr("单独指定的结果方式优先于应用和全局规则。手动输入始终先预览。"))
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

struct ActionLibraryView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var agents: AIAgentManager
    @EnvironmentObject private var workflows: CustomWorkflowManager
    @EnvironmentObject private var services: AIServiceRegistry
    @EnvironmentObject private var keys: HotkeyManager
    @ViewState private var query = ""
    @ViewState private var wizard = false
    @ViewState private var category: LibraryCategory = .all
    private struct Transfer: Identifiable {
        let id = UUID()
        let source: ActionTemplate?
    }
    @ViewState private var transfer: Transfer?

    var body: some View {
        VStack(spacing: 0) {
            SettingsPageHeader(.actions) {
                Button { state.openPalette(for: nil, manual: true) } label: {
                    Label(tr("手动输入"), systemImage: "text.cursor")
                }
                Menu {
                    Button(tr("AI 动作"), action: newAgent).disabled(agents.isDamaged)
                    Button(tr("HTTP 工作流")) { wizard = true }.disabled(!workflows.canEdit)
                    Button(tr("空白工作流")) { createWorkflow(CustomWorkflow(name: tr("新工作流"))) }
                        .disabled(!workflows.canEdit)
                    Divider()
                    Button(tr("导入动作模板")) { transfer = Transfer(source: nil) }
                        .disabled(agents.isDamaged || !workflows.canEdit)
                } label: { Label(tr("新建动作"), systemImage: "plus") }
                .menuStyle(.button).menuIndicator(.hidden)
                .buttonStyle(SettingsActionStyle(prominent: true))
                .fixedSize()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    LibraryPaletteShortcut()
                    if category != .http && (services.enabledServices.isEmpty || services.blockingIssue != nil) {
                        HStack {
                            Text(tr("连接模型后即可使用 AI 动作。HTTP 工作流可独立运行。"))
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Button(tr("配置服务")) { state.selectedSettingsTab = .services }
                                .buttonStyle(.link)
                        }
                        .padding(.horizontal, 3)
                    }
                    LibraryFilter(category: $category, query: $query)
                    catalog
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
            }
        }
        .sheet(item: $transfer) { operation in
            ActionTemplateTransfer(source: operation.source) { template in
                if let agent = template.makeAgent() {
                    agents.upsert(agent)
                    state.showSettingsAgent(agent.id, section: .bindings)
                } else if let workflow = template.makeWorkflow() {
                    createWorkflow(workflow)
                }
            }
        }
        .sheet(isPresented: $wizard) {
            HTTPActionWizard { workflow in
                var draft = workflow
                draft.outputMode = .showFloatingPanel
                createWorkflow(draft)
            }
        }
    }

    private var catalog: some View {
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let ai = agents.agents.filter { category.matches(.agent($0), query: filter) }
        let http = workflows.workflows.filter { category.matches(.workflow($0), query: filter) }
        return VStack(alignment: .leading, spacing: 12) {
            if !ai.isEmpty || !http.isEmpty {
                VStack(spacing: 0) {
                    HStack(spacing: 9) {
                        Text(tr("动作")).frame(maxWidth: .infinity, alignment: .leading)
                        Text(tr("快捷键")).frame(width: 112)
                        Text(tr("完成后")).frame(width: 164)
                        Color.clear.frame(width: 24, height: 1)
                    }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.settingsMuted)
                    .padding(.horizontal, 16).frame(height: 35)
                    .background(Color.primary.opacity(0.018))
                    Divider()
                    ForEach(ai) { agent in
                        let shortcut = keys.globalAgentShortcut(for: agent.id)
                        let enabled = services.enabledServices.filter {
                            agent.isServiceIncluded($0.id) && $0.setupIssue(for: agent) == nil
                        }
                        let destination = enabled.isEmpty ? tr("未配置") : enabled.map(\.displayName).joined(separator: ", ")
                        row(target: .agent(agent.id), title: agent.name, symbol: StatusCommand.agent(agent).symbol,
                            detail: "AI  ·  " + destination,
                            shortcut: shortcut.map { keys.shortcutDescription(for: $0) },
                            mode: Binding(get: { agent.outputMode }, set: { mode in
                                guard var updated = agents.agents.first(where: { $0.id == agent.id }) else { return }
                                updated.outputMode = mode
                                agents.update(updated)
                            }), export: { ActionTemplate(agent: agent) }, edit: { state.showSettingsAgent(agent.id, section: .profile) })
                        if agent.id != ai.last?.id || !http.isEmpty { Divider().padding(.leading, 63) }
                    }
                    ForEach(http) { workflow in
                        let shortcut = keys.globalWorkflowShortcut(for: workflow.id)
                        let host = URL(string: workflow.trimmedEndpointURL)?.host ?? tr("未配置")
                        let edit = { state.selectedWorkflowSettingsID = workflow.id; state.selectedSettingsTab = .workflows }
                        row(target: .workflow(workflow.id), title: workflow.resolvedName, symbol: "arrow.triangle.branch",
                            detail: "HTTP  ·  " + host, shortcut: shortcut.map { keys.shortcutDescription(for: $0) },
                            mode: Binding(get: { workflow.outputMode }, set: { mode in
                                guard var updated = workflows.workflows.first(where: { $0.id == workflow.id }) else { return }
                                updated.outputMode = mode
                                workflows.update(updated)
                            }), editable: workflows.canEdit, export: { ActionTemplate(workflow: workflow) }, edit: edit)
                        if workflow.id != http.last?.id { Divider().padding(.leading, 63) }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .settingsSurface()
            } else if filter.isEmpty && category == .http && workflows.canEdit {
                VStack(spacing: 12) {
                    ActionMark(symbol: "arrow.triangle.branch", size: 40)
                    Text(tr("将选中文字发送到自己的服务")).font(.headline)
                    Text(tr("从响应中选择显示和写回字段，先用示例在本机验证。"))
                        .foregroundStyle(Color.settingsMuted)
                    Button(tr("新建 HTTP 工作流…")) { wizard = true }
                        .buttonStyle(SettingsActionStyle(prominent: true))
                }
                .padding(.vertical, 30).frame(maxWidth: .infinity).settingsSurface()
            } else {
                VStack(spacing: 10) {
                    Text(tr("没有匹配的动作")).foregroundStyle(.secondary)
                    Button(tr("清除搜索")) { query = ""; category = .all }.buttonStyle(.link)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 32).settingsSurface()
            }
            if agents.isDamaged {
                Button(tr("检查 Agent 设置")) { state.selectedSettingsTab = .agents }
            }
            if (filter.isEmpty && category != .ai) || workflows.blockingIssue != nil {
                HStack {
                    Button {
                        state.selectedSettingsTab = .workflows
                    } label: {
                        Label(workflows.blockingIssue != nil ? tr("检查工作流设置") :
                                (workflows.workflows.isEmpty ? tr("试用离线示例") : tr("管理工作流")),
                              systemImage: "arrow.triangle.branch")
                    }
                    Spacer()
                }
                .buttonStyle(.link).padding(.horizontal, 4).padding(.top, 4)
            }
        }
    }

    private func row(target: ExecutionTriggerTarget, title: String, symbol: String, detail: String, shortcut: String?,
                     mode: Binding<AIResultHandlingMode?>, editable: Bool = true,
                     export: @escaping () -> ActionTemplate, edit: @escaping () -> Void) -> some View {
        HStack(spacing: 9) {
            Button(action: edit) {
                HStack(spacing: 12) {
                    ActionMark(symbol: symbol, size: 35)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: title.isEmpty ? tr("未命名 Agent") : title).font(.system(size: 14, weight: .medium))
                        Text(verbatim: detail).font(.system(size: 12)).foregroundStyle(.secondary).truncationMode(.middle)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            LibraryShortcutButton(target: target, title: title, shortcut: shortcut)
            Menu {
                ActionOutputPicker(mode: mode).pickerStyle(.inline)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: symbolForOutput(mode.wrappedValue))
                        .frame(width: 15).foregroundStyle(mode.wrappedValue == nil ? Color.settingsMuted : .settingsAccent)
                    Text(outputLabel(mode.wrappedValue))
                        .lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 1)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
                }
                .font(.system(size: 13))
                .foregroundStyle(mode.wrappedValue == nil ? Color.settingsMuted : Color.primary)
                .padding(.horizontal, 13).frame(width: 164, height: 30).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .frame(width: 164).disabled(!editable)
            .help(mode.wrappedValue?.displayName ?? tr("跟随应用规则"))
            .accessibilityLabel(title + " · " + tr("完成后"))
            .accessibilityValue(mode.wrappedValue?.displayName ?? tr("跟随应用规则"))
            Menu {
                Button(tr("编辑"), action: edit)
                Button(tr("导出动作模板")) { transfer = Transfer(source: export()) }
            } label: { Image(systemName: "ellipsis").frame(width: 20, height: 26) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .frame(width: 24)
            .foregroundStyle(Color.settingsMuted)
            .accessibilityLabel(title + " · " + tr("更多"))
        }
        .padding(.horizontal, 16)
        .frame(height: 61)
        .modifier(LibraryRowHover())
    }

    private func outputLabel(_ output: AIResultHandlingMode?) -> String {
        switch output {
        case .appendAfterSelection: tr("增添")
        case .copyResult: tr("复制")
        case .showFloatingPanel: tr("仅预览")
        case .replaceSelection: tr("替换")
        case nil: tr("跟随应用规则")
        }
    }

    private func symbolForOutput(_ output: AIResultHandlingMode?) -> String {
        switch output {
        case .appendAfterSelection: "text.insert"
        case .replaceSelection: "arrow.triangle.2.circlepath"
        case .copyResult: "doc.on.doc"
        case .showFloatingPanel: "macwindow"
        case nil: "square.grid.2x2"
        }
    }

    private func newAgent() {
        let agent = AIAgent(id: UUID(), name: tr("新 Agent"), systemPrompt: "", temperature: 0.2, maxTokens: 1024)
        agents.upsert(agent)
        state.showSettingsAgent(agent.id, section: .profile)
    }

    private func createWorkflow(_ workflow: CustomWorkflow) {
        guard workflows.canEdit else { return }
        workflows.upsert(workflow)
        state.selectedWorkflowSettingsID = workflow.id
        state.selectedSettingsTab = .workflows
    }
}
