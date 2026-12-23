import SwiftUI

struct WorkbenchView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var agents: AIAgentManager
    @EnvironmentObject private var registry: AIServiceRegistry
    @EnvironmentObject private var hotkeys: HotkeyManager
    @StateObject private var model = WorkbenchModel()
    @ViewState private var agentID: UUID?
    @ViewState private var serviceID: UUID?
    @ViewState private var copied = false
    @ViewState private var confirmExample = false
    @ViewState private var noClipboardText = false
    @FocusState private var inputFocused: Bool

    private var agent: AIAgent? {
        agents.agents.first { $0.id == agentID } ?? agents.agents.first
    }

    private var services: [AIServiceConfig] {
        guard let agent else { return [] }
        return registry.enabledServices.filter { agent.isServiceIncluded($0.id) }
    }

    private var service: AIServiceConfig? {
        services.first { $0.id == serviceID } ?? services.first
    }

    private var isLocal: Bool { model.mode == .local }
    private var isJSON: Bool { isLocal && model.tool == .formatJSON }
    private var textFont: Font { .system(size: 15, design: isJSON ? .monospaced : .default) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if isLocal { tools } else { agentControls }
            HStack(alignment: .top, spacing: 14) {
                editor
                output
            }
            setupRow
        }
        .padding(22)
        .onChange(of: agent) { _ in
            guard !isLocal else { return }
            if !services.contains(where: { $0.id == serviceID }) { serviceID = nil }
            model.refresh()
        }
        .onChange(of: service) { _ in if !isLocal { model.refresh() } }
        .onChange(of: model.result) { _ in copied = false }
        .onDisappear { model.stop() }
        .onAppear {
            appState.refreshPermissionStatus(reloadHotkeyRegistration: false)
            if isLocal && model.result.isEmpty { model.refresh() }
        }
        .alert("用示例替换当前输入？", isPresented: $confirmExample) {
            Button("使用示例", role: .destructive) { model.useExample() }
            Button("取消", role: .cancel) {}
        }
        .alert("剪贴板中没有可粘贴的文本", isPresented: $noClipboardText) {
            Button("好", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack(spacing: 13) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 50, height: 50)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("文本工作台").font(.system(size: 23, weight: .bold))
                Label {
                    Text(privacyHint).lineLimit(1).truncationMode(.middle)
                } icon: {
                    Image(systemName: isLocal ? "lock.fill" : "network")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Picker("处理方式", selection: Binding(get: { model.mode }, set: { model.select($0) })) {
                Text("本地工具").tag(WorkbenchModel.Mode.local)
                Text("AI Agent").tag(WorkbenchModel.Mode.agent)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 216)
            .controlSize(.large)
        }
    }

    private var privacyHint: String {
        if isLocal { return "在本机实时处理，不联网，也不记录历史" }
        guard let service else { return "选择供应商后即可使用，工作台不记录历史" }
        let url = URL(string: service.endpointURLString)
        let host = url?.host ?? service.displayName
        let warning = url?.scheme?.lowercased() == "http" ? "明文 HTTP · " : ""
        return "\(warning)运行时只发送到 \(host)，不记录历史"
    }

    private var tools: some View {
        HStack(spacing: 8) {
            ForEach(LocalTextAction.allCases) { action in
                let active = model.tool == action
                Button {
                    model.select(action)
                } label: {
                    Label(action.title, systemImage: action.icon)
                        .font(.system(size: 13, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? Color.accentColor : Color.primary)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(active ? Color.accentColor.opacity(0.12) : Color.clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(active ? Color.accentColor.opacity(0.28) : .secondary.opacity(0.25)))
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
            Spacer()
            sampleButton
        }
    }

    private var agentControls: some View {
        HStack(spacing: 12) {
            Picker("Agent", selection: Binding(get: { agent?.id }, set: { agentID = $0 })) {
                ForEach(agents.agents) { agent in Text(agent.name).tag(Optional(agent.id)) }
            }
            .frame(maxWidth: 220)
            if services.isEmpty {
                Text(registry.enabledServices.isEmpty ? "尚未启用供应商" : "此 Agent 未选用任何供应商")
                    .foregroundStyle(.secondary)
                Button(registry.enabledServices.isEmpty ? "配置供应商" : "编辑 Agent") {
                    appState.openSettings(registry.enabledServices.isEmpty ? .services : .agents)
                }
            } else {
                Picker("供应商", selection: Binding(get: { service?.id }, set: { serviceID = $0 })) {
                    ForEach(services) { service in
                        Text("\(service.displayName) · \(service.model)").tag(Optional(service.id))
                    }
                }
                .frame(maxWidth: 340)
            }
            Spacer()
            sampleButton
        }
        .frame(height: 32)
    }

    private var sampleButton: some View {
        Button {
            if model.showingExample || model.input.isEmpty { model.useExample() }
            else { confirmExample = true }
        } label: {
            Label("载入示例", systemImage: "doc.text")
        }
        .buttonStyle(.link)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label("原文", systemImage: "text.alignleft").font(.headline)
                if model.showingExample {
                    Text("示例").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.canRestore {
                    Button {
                        model.restoreInput()
                        inputFocused = true
                    } label: {
                        Label("撤销", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(.borderless)
                    .help("恢复上一次操作前的原文")
                }
                Button {
                    if let text = NSPasteboard.general.string(forType: .string), !text.isEmpty {
                        model.replaceInput(with: text)
                        inputFocused = true
                    } else {
                        noClipboardText = true
                    }
                } label: {
                    Label("粘贴", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.borderless)
                Button {
                    model.replaceInput(with: "")
                    inputFocused = true
                } label: {
                    Image(systemName: "xmark.circle").frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .disabled(model.input.isEmpty)
                .accessibilityLabel("清空输入")
                .help("清空输入")
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            Divider()
            ZStack(alignment: .topLeading) {
                if model.input.isEmpty {
                    Text("在这里输入或粘贴文本…")
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 5)
                }
                TextEditor(text: Binding(get: { model.input }, set: { model.edit($0) }))
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled()
                    .focused($inputFocused)
                    .accessibilityLabel("原文")
            }
            .font(textFont)
            .lineSpacing(5)
            .padding(.horizontal, 13)
            .padding(.vertical, 16)
            Divider()
            HStack {
                if let count = model.inputCount {
                    Text("\(count) 字符").foregroundStyle(.secondary).monospacedDigit()
                } else if model.exceedsAgentLimit {
                    Text("超过 12,000 字符").foregroundStyle(.orange)
                }
                Spacer()
                if isLocal {
                    Label("实时预览", systemImage: "bolt.fill").foregroundStyle(.secondary)
                } else if model.isRunning {
                    Button("停止生成", action: model.stop)
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button {
                        if let agent, let service { model.run(agent: agent, service: service) }
                    } label: {
                        Label("运行  ⌘↩", systemImage: "sparkles")
                    }
                    .keyboardShortcut(.return, modifiers: [.command])
                    .buttonStyle(.borderedProminent)
                    .disabled(service == nil || model.input.isEmpty || model.exceedsAgentLimit)
                }
            }
            .font(.callout)
            .padding(.horizontal, 16)
            .frame(height: 50)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .workbenchPane(highlighted: inputFocused)
    }

    private var output: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label("结果", systemImage: "checkmark.circle").font(.headline)
                if !model.changeSummary.isEmpty {
                    Text(model.changeSummary)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if model.isRunning || model.isPreparing { ProgressView().controlSize(.small) }
                if model.stopped { Text("已停止").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button {
                    model.replaceInput(with: model.result)
                    inputFocused = true
                } label: {
                    Label("用作原文", systemImage: "arrow.turn.up.left")
                }
                .buttonStyle(.borderless)
                .disabled(model.result.isEmpty || model.isRunning || model.input == model.result)
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            Divider()
            if let issue = model.issue {
                Label(issue, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .lineLimit(5)
                    .textSelection(.enabled)
                    .padding(16)
            }
            if model.result.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: isLocal ? "text.alignleft" : "sparkles")
                        .font(.system(size: 26))
                        .foregroundStyle(.tertiary)
                    Text(outputHint)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if !isLocal && services.isEmpty {
                        Button("打开设置") {
                            appState.openSettings(registry.enabledServices.isEmpty ? .services : .agents)
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.result.utf8.count > 32_768 {
                LongResultView(text: model.result, monospaced: isJSON)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(verbatim: model.result)
                        .font(textFont)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Text("\(model.resultCount) 字符").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button {
                    copied = PasteboardManager.shared.copy(model.result)
                } label: {
                    Label(copied ? "已复制" : "复制结果", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .buttonStyle(.borderedProminent)
                .disabled(model.result.isEmpty)
                .help("复制结果 (⇧⌘C)")
            }
            .font(.callout)
            .padding(.horizontal, 16)
            .frame(height: 50)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .workbenchPane(highlighted: false)
    }

    private var outputHint: String {
        if model.isPreparing { return "正在本机处理…" }
        if model.issue != nil { return "请检查输入后重试" }
        if isLocal { return "处理后的文本会显示在这里" }
        if model.isRunning { return "正在等待供应商响应…" }
        if services.isEmpty { return "配置供应商后即可在这里试用 Agent" }
        return "按 ⌘↩ 运行当前 Agent"
    }

    private var setupRow: some View {
        HStack(spacing: 16) {
            Text("在其他应用中使用").font(.callout.weight(.medium))
            Spacer()
            setupLink("辅助功能", ready: appState.hasAccessibilityPermission) {
                if appState.hasAccessibilityPermission { appState.openSettings(.general) }
                else { appState.presentPermissionGuideIfNeeded() }
            }
            setupLink("AI 供应商", ready: !registry.enabledServices.isEmpty) { appState.openSettings(.services) }
            setupLink("Agent 快捷键", ready: !hotkeys.agentShortcutAssignments.isEmpty) { appState.openSettings(.agents) }
        }
    }

    private func setupLink(_ title: String, ready: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: ready ? "checkmark.circle.fill" : "circle.dotted")
                    .foregroundStyle(ready ? Color.green : Color.secondary)
                Text(title)
                Image(systemName: "chevron.right").font(.caption2)
            }
            .font(.callout)
        }
        .buttonStyle(.plain)
        .accessibilityValue(ready ? "已配置" : "待配置")
    }
}

private extension View {
    func workbenchPane(highlighted: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return background(Color(nsColor: .textBackgroundColor), in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(highlighted ? Color.accentColor.opacity(0.65) : Color.secondary.opacity(0.20)))
    }
}
