import OneclickCore
import OneclickReview
import SwiftUI

struct WorkbenchView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var agents: AIAgentManager
    @EnvironmentObject private var registry: AIServiceRegistry
    @EnvironmentObject private var hotkeys: HotkeyManager
    @ObservedObject var model: WorkbenchModel
    @ViewState private var agentID: UUID?
    @ViewState private var deviceAgentID: UUID? = AIAgent.summaryID
    @ViewState private var serviceID: UUID?
    @ViewState private var copyFeedback = ResultCopyFeedback<Int>()
    @ViewState private var confirmExample = false
    @ViewState private var review: WorkbenchModel.ResultReview?
    @ViewState private var noClipboardText = false
    @ViewState private var copyFailed = false
    @FocusState private var inputFocused: Bool
    @ViewState private var focusAfterReview: Int?
    private var editor: NativeTextPane.Editor { model.inputEditor }

    private var agent: AIAgent? {
        let id = isDevice ? deviceAgentID : agentID
        return agents.agents.first { $0.id == id } ?? agents.agents.first
    }

    private var services: [AIServiceConfig] {
        guard let agent else { return [] }
        return registry.enabledServices.filter { agent.isServiceIncluded($0.id) }
    }

    private var service: AIServiceConfig? {
        let available = services
        return available.first { $0.id == serviceID } ?? available.first
    }

    private var isLocal: Bool { model.mode == .local }
    private var isDevice: Bool { model.mode == .onDevice }
    private var canRun: Bool {
        agent != nil && !model.input.isEmpty && !model.exceedsAgentLimit &&
            setupIssue == nil && (!isDevice || model.canRunOnDevice)
    }

    // Keep Run, its keyboard shortcut and the recovery action in sync while
    // a provider is being edited. These checks never access credentials.
    private var setupIssue: (message: String, tab: SettingsTab)? {
        guard model.isAIMode else { return nil }
        if agents.isDamaged { return (tr("无法读取 Agent 配置，已暂停调用。"), .agents) }
        guard model.mode == .agent else { return nil }
        if let issue = registry.blockingIssue { return (issue.localizedDescription, .services) }
        guard let service, let agent else {
            if registry.enabledServices.isEmpty { return (tr("配置供应商后即可在这里试用 Agent"), .services) }
            return (tr("当前 Agent 未选用任何已启用的供应商，请在 Agent 页检查配置"), .agents)
        }
        return service.setupIssue(for: agent).map { ($0, .services) }
    }

    private var isJSON: Bool { isLocal && model.tool == .formatJSON }
    private var textFont: Font { .system(size: 15, design: isJSON ? .monospaced : .default) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if model.mode == .compare {
                DraftComparisonView(model: model.comparison,
                                    ready: { model.mode == .compare && model.readyForAction() },
                                    workbenchInput: model.input) { text, version in
                    if model.acceptReview(text, from: version) { focusAfterReview = model.generation }
                }
            } else {
                if isLocal {
                    tools
                } else if agents.isDamaged {
                    HStack {
                        Label(tr("无法读取 Agent 配置，已暂停调用。"), systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                        Button(tr("打开设置")) { appState.openSettings(.agents) }
                        Spacer()
                    }
                    .frame(height: 32)
                } else {
                    agentControls
                }
                HStack(alignment: .top, spacing: 14) {
                    inputPane
                    output
                }
                setupRow
            }
        }
        .padding(22)
        .onChange(of: agent) { _ in
            guard model.isAIMode else { return }
            if !isDevice && !services.contains(where: { $0.id == serviceID }) { serviceID = nil }
            model.refresh()
        }
        .onChange(of: service) { _ in if model.mode == .agent { model.refresh() } }
        .task(id: model.mode) { await model.checkDeviceModel() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if isDevice && !model.isRunning { Task { await model.checkDeviceModel() } }
        }
        .task(id: model.waitingForComposition) {
            guard model.waitingForComposition else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { model.dismissCompositionHint() }
        }
        .resultCopyFeedback($copyFeedback, revision: model.generation)
        .onChange(of: model.generation) { _ in review = nil }
        .sheet(item: $review) { request in
            DraftReviewSheet(input: request.input, result: request.result, monospaced: request.monospaced,
                             isCurrent: { review?.id == request.id && model.generation == request.id }) {
                if model.acceptResult($0, from: request) { editor.focus() }
            }
        }
        .onDisappear { model.stop() }
        .onAppear {
            appState.refreshPermissionStatus(reloadHotkeyRegistration: false)
            if isLocal && model.result.isEmpty { model.refresh() }
        }
        .alert(tr("用示例替换当前输入？"), isPresented: $confirmExample) {
            Button(tr("使用示例"), role: .destructive) { model.useExample() }
            Button(tr("取消"), role: .cancel) {}
        }
        .alert(tr("无法复制到剪贴板，请重试。"), isPresented: $copyFailed) { Button(tr("好"), role: .cancel) {} }
        .alert(tr("剪贴板中没有可粘贴的文本"), isPresented: $noClipboardText) {
            Button(tr("好"), role: .cancel) {}
        }
    }

    private var header: some View {
        HStack(spacing: 13) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 50, height: 50)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                if model.waitingForComposition {
                    Label(tr("请先完成输入法选字，再重试"), systemImage: "keyboard")
                        .font(.headline).frame(height: 28)
                } else {
                    Text(tr("文本工作台")).font(.system(size: 23, weight: .bold))
                }
                let hint = privacyHint
                let icon = privacyIcon
                Label {
                    Text(hint).lineLimit(2).truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true).help(hint)
                } icon: {
                    Image(systemName: icon)
                }
                .font(.callout)
                .foregroundStyle(icon == "lock.open" ? Color.orange : Color.secondary)
            }
            Spacer(minLength: 0)
            Picker(tr("处理方式"), selection: Binding(get: { model.mode }, set: { model.select($0) })) {
                Text(tr("本地工具")).tag(WorkbenchModel.Mode.local)
                Text(tr("对比")).tag(WorkbenchModel.Mode.compare)
                Text(tr("本机 AI")).tag(WorkbenchModel.Mode.onDevice)
                Text(tr("供应商 AI")).tag(WorkbenchModel.Mode.agent)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: InterfaceLanguage.current == .english ? 402 : 345)
            .controlSize(.large)
        }
    }

    private var privacyHint: String {
        if model.mode == .compare { return tr("仅在本机对比，不联网，也不记录历史") }
        if isLocal { return tr("在本机实时处理，不联网，也不记录历史") }
        if isDevice { return tr("仅使用 Apple 本机模型，不转发给供应商") }
        if agents.isDamaged || registry.blockingIssue != nil { return tr("调用已暂停，工作台不记录历史") }
        guard let service else { return tr("选择供应商后即可使用，工作台不记录历史") }
        guard let address = HTTPTransport.displayOrigin(service.endpointURLString) else {
            return tr("请检查地址、协议和端口。")
        }
        return tr("\(address) · 仅运行时发送，不记录历史")
    }

    private var privacyIcon: String {
        if isDevice { return "cpu" }
        if isLocal || model.mode == .compare { return "lock.fill" }
        guard let service else { return "network" }
        return service.endpointURLString.lowercased().hasPrefix("http:") ? "lock.open" : "network"
    }

    private var tools: some View {
        HStack(spacing: 8) {
            TextPipelineBar(model: model)
            Spacer(minLength: 0)
            sampleButton
        }
    }

    private var agentControls: some View {
        HStack(spacing: 12) {
            Picker("Agent", selection: Binding(get: { agent?.id }, set: { value in
                if isDevice { deviceAgentID = value } else { agentID = value }
            })) {
                ForEach(agents.agents) { agent in Text(agent.name).tag(Optional(agent.id)) }
            }
            .frame(maxWidth: 220)
            if isDevice {
                if model.deviceStatus == .checking { ProgressView().controlSize(.small) }
                Label("Apple Foundation Models", systemImage: "cpu")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if registry.blockingIssue != nil {
                Label(tr("供应商已暂停使用"), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                Button(tr("检查供应商设置")) { appState.openSettings(.services) }
            } else if services.isEmpty {
                Text(registry.enabledServices.isEmpty ? tr("尚未启用供应商") : tr("此 Agent 未选用任何供应商"))
                    .foregroundStyle(.secondary)
                Button(registry.enabledServices.isEmpty ? tr("配置供应商") : tr("编辑 Agent")) {
                    appState.openSettings(registry.enabledServices.isEmpty ? .services : .agents)
                }
            } else {
                Picker(tr("所选供应商"), selection: Binding(get: { service?.id }, set: { serviceID = $0 })) {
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
            guard model.readyForAction() else { return }
            if model.showingExample || model.input.isEmpty { model.useExample() }
            else { confirmExample = true }
        } label: {
            Label(tr("载入示例"), systemImage: "doc.text")
        }
        .buttonStyle(.link)
    }

    var inputEditorPane: NativeTextPane {
        let title = tr("原文")
        let label = model.showingExample ? tr("\(title)（示例）") : title
        return NativeTextPane(text: model.input, monospaced: isJSON, label: label,
                              inset: .zero, editor: editor, onEdit: { model.edit($0) })
    }

    var inputRestoreButton: some View {
        Button {
            guard model.mode != .compare, model.canRestore,
                  let root = editor.view?.window?.contentView else { return }
            model.restoreInput()
            // Deliver the restored draft before the next queued edit reaches TextKit.
            root.layoutSubtreeIfNeeded()
            editor.focus()
        } label: {
            Label(tr("撤销"), systemImage: "arrow.uturn.backward")
        }
        .buttonStyle(.borderless)
        .keyboardShortcut("z", modifiers: [.command, .option])
        .help(tr("恢复上一次操作前的原文 (⌥⌘Z)"))
    }

    private var inputPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label(tr("原文"), systemImage: "text.alignleft").font(.headline)
                if model.showingExample {
                    Text(tr("示例")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.canRestore { inputRestoreButton }
                Button {
                    guard model.readyForAction() else { return }
                    if let text = NSPasteboard.general.string(forType: .string), !text.isEmpty {
                        model.replaceInput(with: text)
                        editor.focus()
                    } else {
                        noClipboardText = true
                    }
                } label: {
                    Label(tr("粘贴"), systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.borderless)
                Button {
                    model.replaceInput(with: "")
                    editor.focus()
                } label: {
                    Image(systemName: "xmark.circle").frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .disabled(model.input.isEmpty)
                .accessibilityLabel(tr("清空输入"))
                .help(tr("清空输入"))
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            Divider()
            ZStack(alignment: .topLeading) {
                if model.input.isEmpty {
                    Text(tr("在这里输入或粘贴文本…"))
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 5)
                }
                inputEditorPane
                    .focused($inputFocused)
                    .onAppear {
                        guard let focusAfterReview else { return }
                        self.focusAfterReview = nil
                        // The representable can appear one turn before its
                        // NSTextView is attached to the window.
                        DispatchQueue.main.async {
                            if model.mode == .local && model.generation == focusAfterReview { editor.focus() }
                        }
                    }
            }
            .font(textFont)
            .lineSpacing(5)
            .padding(.horizontal, 13)
            .padding(.vertical, 16)
            Divider()
            HStack {
                if let count = model.inputCount {
                    Text(tr("\(count) 字符")).foregroundStyle(.secondary).monospacedDigit()
                } else if model.exceedsAgentLimit {
                    Text(tr("超过 12,000 字符")).foregroundStyle(.orange)
                }
                Spacer()
                if isLocal {
                    Label(tr("实时预览"), systemImage: "bolt.fill").foregroundStyle(.secondary)
                } else if model.isRunning {
                    Button(tr("停止生成"), action: model.stop)
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button {
                        guard let agent else { return }
                        if isDevice { model.runOnDevice(agent: agent) }
                        else if let service { model.run(agent: agent, service: service) }
                    } label: {
                        Label(tr("运行  ⌘↩"), systemImage: "sparkles")
                    }
                    .keyboardShortcut(.return, modifiers: [.command])
                    .buttonStyle(.borderedProminent)
                    .disabled(!canRun)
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
        let copied = copyFeedback.confirmed == model.generation
        let title = !model.result.isEmpty && !model.hasCompletedResult ? tr("预览") : tr("结果")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label(title, systemImage: model.hasCompletedResult ? "checkmark.circle" : "text.alignleft")
                    .font(.headline)
                if !model.changeSummary.isEmpty {
                    Text(model.changeSummary)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if model.isRunning || model.isPreparing { ProgressView().controlSize(.small) }
                if model.stopped { Text(tr("已停止")).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button {
                    if model.useResultAsInput() { editor.focus() }
                } label: {
                    Label(tr("用作原文"), systemImage: "arrow.turn.up.left")
                }
                .buttonStyle(.borderless)
                .disabled(!model.hasCompletedChanges)
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            Divider()
            if isJSON, model.input.utf8.count >= NativeTextPane.largeResultThreshold,
               model.isPreparing || model.hasCompletedResult {
                ZStack {
                    JSONPreviewPane(text: model.isPreparing ? "" : model.result, label: title)
                        .accessibilityHidden(model.isPreparing)
                        .allowsHitTesting(!model.isPreparing)
                    if model.isPreparing { emptyOutput }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.result.isEmpty {
                emptyOutput
            } else {
                if let issue = model.issue {
                    Label(issue, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).lineLimit(3).textSelection(.enabled)
                        .padding(.horizontal, 14).padding(.top, 10)
                }
                if model.stopped {
                    Text(tr("结果未完成。按 ⌘↩ 重试，或选中文字按 ⌘C 复制。"))
                        .font(.callout).foregroundStyle(.secondary)
                        .padding(.horizontal, 14).padding(.top, 10)
                }
                NativeTextPane(text: model.result, monospaced: isJSON, label: title)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Group {
                    if let count = model.resultCount {
                        Text(tr("\(count) 字符"))
                    } else {
                        Text(model.result.utf8.count.formatted(.byteCount(style: .file)))
                    }
                }
                .foregroundStyle(.secondary).monospacedDigit()
                Spacer(minLength: 5)
                if model.hasCompletedChanges {
                    let supported = DraftReview.supported(model.input, model.result)
                    Button {
                        review = model.reviewResult()
                    } label: {
                        ViewThatFits(in: .horizontal) {
                            Label(tr("审阅"), systemImage: "checklist").fixedSize()
                            Image(systemName: "checklist")
                        }
                    }
                    .buttonStyle(.borderless)
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .accessibilityLabel(tr("审阅改动"))
                    .help(supported ? tr("逐处选择要保留的改动 (⇧⌘D)") : tr("审阅适用于不超过 128 KiB 的原文和结果。"))
                    .disabled(!supported)
                }
                Button {
                    guard let text = model.resultForCopy() else { return }
                    let generation = model.generation
                    let success = PasteboardManager.shared.copy(text)
                    copyFeedback.record(generation, succeeded: success)
                    copyFailed = !success
                } label: {
                    ResultCopyLabel(copied: copied)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .buttonStyle(.borderedProminent)
                .disabled(!model.hasCompletedResult)
                .help(tr("复制结果 (⇧⌘C)"))
            }
            .font(.callout)
            .padding(.horizontal, 16)
            .frame(height: 50)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .workbenchPane(highlighted: false)
    }

    private var emptyOutput: some View {
        let message = outputMessage
        return ViewThatFits(in: .vertical) {
            VStack(spacing: 12) {
                Image(systemName: model.issue != nil ? "exclamationmark.triangle" : (isLocal ? "text.alignleft" : "sparkles"))
                    .font(.system(size: 26))
                    .foregroundStyle(model.issue == nil ? Color.secondary.opacity(0.55) : Color.orange)
                message
            }
            .fixedSize(horizontal: false, vertical: true)
            message.fixedSize(horizontal: false, vertical: true)
            ScrollView { message }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var outputMessage: some View {
        VStack(spacing: 8) {
            if let issue = model.issue {
                Text(issue).textSelection(.enabled)
                if let location = model.jsonIssue {
                    HStack(spacing: 10) {
                        Button(tr("定位到原文")) { showIssue(location) }
                        if location.reason == .trailingComma {
                            Button(tr("移除多余逗号")) { showIssue(location, removeComma: true) }
                                .buttonStyle(.borderedProminent)
                                .help(tr("只删除这一处逗号，可按 ⌘Z 撤销"))
                        }
                    }
                }
            } else if let setupIssue {
                Text(setupIssue.message).foregroundStyle(.secondary)
                Button(tr("打开设置")) { appState.openSettings(setupIssue.tab) }
            } else {
                Text(outputHint).foregroundStyle(.secondary)
                if isDevice && !model.canRunOnDevice && model.deviceStatus != .checking {
                    Button(tr("重新检查")) { Task { await model.checkDeviceModel() } }
                }
            }
        }
        .multilineTextAlignment(.center)
    }

    private func showIssue(_ issue: JSONIssue, removeComma: Bool = false) {
        guard model.readyForAction() else { return }
        let input = model.input
        let generation = model.generation
        Task {
            guard let range = await issue.selection(in: input),
                  model.generation == generation, model.jsonIssue == issue,
                  WorkbenchText.equal(model.input, input), model.readyForAction() else { return }
            if removeComma && issue.reason == .trailingComma {
                editor.removeComma(at: range, in: input)
            } else {
                editor.focus(selecting: range)
            }
        }
    }

    private var outputHint: String {
        if model.isPreparing { return tr("正在本机处理…") }
        if isLocal { return tr("处理后的文本会显示在这里") }
        if isDevice {
            if model.isRunning { return tr("正在本机生成…") }
            if !model.canRunOnDevice { return model.deviceStatus.hint }
            return tr("按 ⌘↩ 在本机运行当前 Agent")
        }
        if model.isRunning { return tr("正在等待供应商响应…") }
        return tr("按 ⌘↩ 运行当前 Agent")
    }

    private var setupRow: some View {
        HStack(spacing: 16) {
            Text(tr("在其他应用中使用")).font(.callout.weight(.medium))
            Spacer()
            setupLink(tr("辅助功能"), ready: appState.hasAccessibilityPermission) {
                if appState.hasAccessibilityPermission { appState.openSettings(.general) }
                else { appState.presentPermissionGuideIfNeeded() }
            }
            setupLink(tr("AI 供应商"), ready: !registry.enabledServices.isEmpty) { appState.openSettings(.services) }
            setupLink(tr("Agent 快捷键"), ready: !hotkeys.agentShortcutAssignments.isEmpty) { appState.openSettings(.agents) }
        }
    }

    func setupLink(_ title: String, ready: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: ready ? "checkmark.circle.fill" : "circle.dotted")
                    .foregroundStyle(ready ? Color.green : Color.secondary)
                    .accessibilityHidden(true)
                Text(title)
                Image(systemName: "chevron.right").font(.caption2)
            }
            .font(.callout)
        }
        .buttonStyle(.plain)
        .accessibilityValue(ready ? tr("已配置") : tr("待配置"))
    }
}

extension View {
    func workbenchPane(highlighted: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return background(Color(nsColor: .textBackgroundColor), in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(highlighted ? Color.accentColor.opacity(0.65) : Color.secondary.opacity(0.20)))
    }
}
