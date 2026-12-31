import SwiftUI

struct CustomWorkflowSettingsTab: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    @ViewState private var confirmDelete = false

    var body: some View {
        VStack(spacing: 0) {
            if let binding = selectedWorkflowBinding {
                workflowHeader(binding.wrappedValue)
                CustomWorkflowConfigurationDetailView(workflow: binding)
                    .id(binding.wrappedValue.id)
            } else {
                SettingsPageHeader(.workflows) { newWorkflow }
                WorkflowExampleView(create: create)
            }
        }
        .modifier(CredentialStatus(store: customWorkflowManager))
    }

    private func workflowHeader(_ workflow: CustomWorkflow) -> some View {
        SettingsObjectHeader(title: workflow.resolvedName, section: .workflows,
                             currentID: workflow.id, placeholder: tr("搜索工作流名称、URL 或响应路径"), matches: filteredWorkflows,
                             choose: { appState.selectedWorkflowSettingsID = $0.id }) {
            Image(systemName: "square.3.layers.3d").font(.system(size: 16)).foregroundStyle(Color.settingsAccent)
        } row: { option in
            VStack(alignment: .leading, spacing: 2) {
                Text(option.resolvedName).lineLimit(1)
                Text(endpointSummary(for: option)).font(.system(size: 12)).foregroundStyle(Color.settingsMuted).lineLimit(1)
            }
            Spacer()
            if let shortcut = hotkeyManager.globalWorkflowShortcut(for: option.id) {
                Text(hotkeyManager.shortcutDescription(for: shortcut)).foregroundStyle(.secondary)
            }
            if workflow.id == option.id { Image(systemName: "checkmark").accessibilityHidden(true) }
        } actions: {
            newWorkflow
            Button(role: .destructive) { confirmDelete = true } label: {
                Label(tr("删除"), systemImage: "trash").labelStyle(.iconOnly)
            }
            .help(tr("删除"))
            .alert(tr("删除当前工作流？"), isPresented: $confirmDelete) {
                Button(tr("删除"), role: .destructive, action: removeSelectedWorkflow)
                Button(tr("取消"), role: .cancel) {}
            } message: {
                Text(tr("同时移除相关快捷键和钥匙串中保存的请求头。"))
            }
        }
    }

    private var newWorkflow: some View {
        Button {
            create(CustomWorkflow(name: tr("新工作流 \(customWorkflowManager.workflows.count + 1)")))
        } label: {
            Label(tr("新增工作流"), systemImage: "plus")
        }
    }

    private func create(_ workflow: CustomWorkflow) {
        customWorkflowManager.upsert(workflow)
        appState.selectedWorkflowSettingsID = workflow.id
    }

    private func filteredWorkflows(_ searchText: String) -> [CustomWorkflow] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return customWorkflowManager.workflows }
        return customWorkflowManager.workflows.filter { workflow in
            workflow.resolvedName.localizedCaseInsensitiveContains(query) ||
            workflow.endpointURL.localizedCaseInsensitiveContains(query) ||
            workflow.httpMethod.displayName.localizedCaseInsensitiveContains(query) ||
            workflow.requestBodyMode.displayName.localizedCaseInsensitiveContains(query) ||
            workflow.responseBodyMode.displayName.localizedCaseInsensitiveContains(query) ||
            workflow.responseTextExtractionMode.displayName.localizedCaseInsensitiveContains(query) ||
            workflow.requestBodyTemplate.localizedCaseInsensitiveContains(query) ||
            workflow.responseDisplayPath.localizedCaseInsensitiveContains(query) ||
            workflow.responseApplyPath.localizedCaseInsensitiveContains(query) ||
            workflow.responseErrorPath.localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedWorkflow: CustomWorkflow? {
        customWorkflowManager.workflows.first { $0.id == appState.selectedWorkflowSettingsID }
            ?? customWorkflowManager.workflows.first
    }

    private var selectedWorkflowBinding: Binding<CustomWorkflow>? {
        guard let selectedWorkflow else { return nil }
        return Binding(
            get: { customWorkflowManager.workflows.first { $0.id == selectedWorkflow.id } ?? selectedWorkflow },
            set: { customWorkflowManager.update($0) }
        )
    }

    private func removeSelectedWorkflow() {
        guard let selectedWorkflow else { return }
        Task {
            guard await customWorkflowManager.delete(selectedWorkflow) else { return }
            hotkeyManager.removeWorkflowShortcuts(forWorkflowID: selectedWorkflow.id)
            if appState.selectedWorkflowSettingsID == selectedWorkflow.id {
                appState.selectedWorkflowSettingsID = customWorkflowManager.workflows.first?.id
            }
        }
    }

    private func endpointSummary(for workflow: CustomWorkflow) -> String {
        let endpoint = workflow.trimmedEndpointURL
        if endpoint.isEmpty {
            return tr("\(workflow.httpMethod.displayName) · 未填写请求 URL")
        }
        let origin = HTTPTransport.displayOrigin(endpoint) ?? tr("请检查地址、协议和端口。")
        return "\(workflow.httpMethod.displayName) · \(origin)"
    }
}

private struct CustomWorkflowConfigurationDetailView: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @Binding var workflow: CustomWorkflow
    @StateObject private var tester = WorkflowTestModel()
    @ViewState private var testing = false
    @ViewState private var templateEditor = NativeTextPane.Editor()
    @ViewState private var insertFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsTabs(selection: $testing, items: [(false, tr("基础配置")), (true, tr("测试工作流"))])
            if testing {
                WorkflowTestView(workflow: $workflow, model: tester)
            } else {
                configuration
            }
        }
        .onChange(of: workflow) { _ in
            if !testing { tester.mode = .offline }
        }
    }

    private var configuration: some View {
        SettingsForm {
            SettingsGroup(tr("基础配置")) {
                SettingsTextField(tr("工作流名称"), text: $workflow.name)
                Divider()
                SettingsFieldRow(tr("请求 URL")) {
                    TextField(tr("请求 URL"), text: $workflow.endpointURL,
                              prompt: Text(verbatim: "https://").foregroundColor(.secondary))
                        .accessibilityLabel(tr("请求 URL"))
                        .settingsInput(invalid: EndpointNotice.isInvalid(workflow.trimmedEndpointURL))
                    EndpointNotice(address: workflow.trimmedEndpointURL)
                }
                if workflow.requiresFullText {
                    Label(tr("模板引用了全文。调用时会尝试读取并发送当前输入框的全部内容或相应字段。"), systemImage: "doc.text.magnifyingglass")
                        .font(.system(size: 12)).foregroundStyle(.orange)
                }
                Divider()
                SettingsPicker(tr("请求方法"), selection: $workflow.httpMethod) {
                    ForEach(CustomWorkflowHTTPMethod.allCases, id: \.self) { method in
                        Text(method.displayName).tag(method)
                    }
                }
                Divider()
                SettingsPicker(tr("请求体类型"), selection: $workflow.requestBodyMode) {
                    ForEach(CustomWorkflowRequestBodyMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Divider()
                SettingsPicker(tr("响应解析方式"), selection: $workflow.responseBodyMode) {
                    ForEach(CustomWorkflowResponseBodyMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Divider()
                SettingsToggle(tr("允许不安全 TLS（跳过证书校验）"), isOn: $workflow.allowsInsecureTLS)
                if workflow.allowsInsecureTLS {
                    Label(tr("无法验证服务器身份。选区和凭据可能泄露，请仅在受信任的测试环境使用。"), systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12)).foregroundStyle(.orange)
                }

                Text(tr("工作流直接请求上方 URL，无需 AI 供应商。可在下方添加鉴权请求头。"))
                    .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
            }

            SettingsGroup(tr("快捷键与结果")) {
                ActionOutputPicker(mode: $workflow.outputMode)
                Divider()
                if let globalShortcutAssignment {
                    WorkflowGlobalShortcutRuleRow(assignment: globalShortcutAssignment) {
                        hotkeyManager.removeWorkflowShortcut(globalShortcutAssignment.id)
                    }
                } else {
                    LabeledContent(tr("全局快捷键")) {
                        Button(tr("新增全局快捷键")) {
                            _ = hotkeyManager.addGlobalWorkflowShortcut(workflowID: workflow.id)
                        }
                        .buttonStyle(SettingsActionStyle())
                    }
                }
            }

            SettingsGroup {
                if workflow.customHeaders.isEmpty {
                    Text(tr("当前未配置自定义请求头。若目标接口需要 Authorization、Cookie、Origin 或其他 Header，请在这里自行添加。"))
                        .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(workflow.customHeaders) { header in
                            if header.id != workflow.customHeaders.first?.id { Divider() }
                            WorkflowHeaderRow(header: $workflow.customHeaders.element(header),
                                              workflowID: workflow.id, endpoint: workflow.trimmedEndpointURL)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                SettingsSectionActionHeader(
                    title: tr("自定义请求头"),
                    buttonHelp: tr("新增请求头"),
                    disabledButtonHelp: tr("继续新增请求头"),
                    isButtonEnabled: true
                ) {
                    workflow.customHeaders.append(.init(name: workflow.customHeaders.isEmpty ? "Authorization" : ""))
                }
            }

            SettingsGroup(tr("请求体模板")) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Menu {
                            ForEach(workflowVariableItems) { item in
                                Button {
                                    insertWorkflowVariable(item.token)
                                } label: {
                                    Text(verbatim: item.title + "  " + item.token)
                                }
                            }
                        } label: {
                            Label(tr("一键插入变量"), systemImage: "plus.circle")
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        Spacer()
                        if insertFailed {
                            Text(tr("请先完成输入，再插入变量。")).font(.system(size: 12)).foregroundStyle(.orange)
                        }
                    }
                    NativeTextPane(text: workflow.requestBodyTemplate, monospaced: true, label: tr("请求体模板"),
                                   pointSize: 13, inset: NSSize(width: 8, height: 10), editor: templateEditor) { text in
                        insertFailed = false
                        workflow.requestBodyTemplate = text
                    }
                    .frame(minHeight: 150)
                    .settingsPane()
                    Text(tr("在光标处插入，或替换选中的内容。点击变量内部可以更换变量。"))
                        .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    Text(requestBodyTemplatePrimaryHint)
                        .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    Text(requestBodyTemplateSecondaryHint)
                        .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                }
            }

            SettingsGroup(tr("响应映射")) {
                if workflow.responseBodyMode == .json {
                    SettingsTextField(tr("显示字段"), text: $workflow.responseDisplayPath, prompt: tr("整包 JSON"))
                        .help(tr("结果窗口显示字段路径（留空则显示整包 JSON）"))
                    Divider()
                    SettingsTextField(tr("写回字段"), text: $workflow.responseApplyPath, prompt: tr("沿用显示字段"))
                        .help(tr("写回 / 增添字段路径（留空则沿用显示字段）"))
                    Divider()
                    SettingsTextField(tr("错误字段"), text: $workflow.responseErrorPath, prompt: tr("可选"))
                        .help(tr("错误字段路径（可选）"))

                    Text(tr("路径支持 `data.answer`、`result.output.text`、`choices[0].message.content` 这类点路径与数组下标写法。"))
                        .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                } else {
                    SettingsPicker(tr("纯文本提取方式"), selection: $workflow.responseTextExtractionMode) {
                        ForEach(CustomWorkflowTextExtractionMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    if workflow.responseTextExtractionMode == .fullText {
                        Text(tr("当前会直接使用整段响应文本；结果窗口显示、写回和错误提示都不再配置单独表达式。"))
                            .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    } else {
                        Divider()
                        SettingsTextField(tr("显示表达式"), text: $workflow.responseDisplayPath,
                                          prompt: workflow.responseTextExtractionMode.displayName)
                            .help(responseDisplayExpressionPlaceholder)
                        Divider()
                        SettingsTextField(tr("写回表达式"), text: $workflow.responseApplyPath, prompt: tr("沿用显示结果"))
                            .help(responseApplyExpressionPlaceholder)
                        Divider()
                        SettingsTextField(tr("错误表达式"), text: $workflow.responseErrorPath, prompt: tr("可选"))
                            .help(responseErrorExpressionPlaceholder)
                    }

                    Text(responseTextExtractionHint)
                        .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                }
            }

            Button {
                testing = true
            } label: {
                Label(tr("打开本地预览"), systemImage: "play.circle")
            }
            .buttonStyle(SettingsActionStyle())
        }
    }

    private var globalShortcutAssignment: WorkflowShortcutAssignment? {
        hotkeyManager.globalWorkflowShortcut(for: workflow.id)
    }

    private var requestBodyTemplatePrimaryHint: String {
        switch workflow.requestBodyMode {
        case .json:
            return tr("模板必须是合法 JSON；占位符会按 JSON 片段直接替换，所以不要再手动给它加双引号。")
        case .rawText:
            return tr("模板会按纯文本原样发送，不再校验 JSON。适合直接把选中文本、脚本、SQL 或其他文本负载发给目标接口。")
        case .formURLEncoded:
            return tr("模板会按 application/x-www-form-urlencoded 发送，例如 `text={{selection.rawText}}&page=1`；占位符变量会自动做表单编码。")
        }
    }

    private var requestBodyTemplateSecondaryHint: String {
        switch workflow.requestBodyMode {
        case .json:
            return tr("如果你选中的内容本身就是网页请求负载 JSON，可直接使用 `{{selection.rawJSON}}` 作为整个请求体。")
        case .rawText:
            return tr("如果接口根本不需要请求体，可以直接留空；测试请求时也支持空输入。")
        case .formURLEncoded:
            return tr("如果你已经拿到完整表单串，可直接贴整段；若只想把当前选中文本作为某个字段，可把它插入到对应 key 的值位置。固定分隔符 `=` / `&` 请直接写在模板里。")
        }
    }

    private var responseDisplayExpressionPlaceholder: String {
        switch workflow.responseTextExtractionMode {
        case .fullText:
            return ""
        case .regex:
            return tr("结果窗口显示正则（命中后取第一个捕获组，否则取整段匹配）")
        case .cssSelector:
            return tr("结果窗口显示 CSS 选择器")
        case .xpath:
            return tr("结果窗口显示 XPath")
        }
    }

    private var responseApplyExpressionPlaceholder: String {
        switch workflow.responseTextExtractionMode {
        case .fullText:
            return ""
        case .regex:
            return tr("写回 / 增添正则（留空则沿用显示结果）")
        case .cssSelector:
            return tr("写回 / 增添 CSS 选择器（留空则沿用显示结果）")
        case .xpath:
            return tr("写回 / 增添 XPath（留空则沿用显示结果）")
        }
    }

    private var responseErrorExpressionPlaceholder: String {
        switch workflow.responseTextExtractionMode {
        case .fullText:
            return ""
        case .regex:
            return tr("错误提示正则（可选）")
        case .cssSelector:
            return tr("错误提示 CSS 选择器（可选）")
        case .xpath:
            return tr("错误提示 XPath（可选）")
        }
    }

    private var responseTextExtractionHint: String {
        switch workflow.responseTextExtractionMode {
        case .fullText:
            return tr("当前响应解析方式为“纯文本 / HTML”，会直接显示整个响应文本。")
        case .regex:
            return tr("正则模式支持 NSRegularExpression 语法；若表达式包含捕获组，则默认取第一个捕获组。")
        case .cssSelector:
            return tr("CSS 模式支持常见选择器：`tag`、`.class`、`#id`、`tag.class`、`父 子`、`父 > 子`、`[attr=value]`。提取结果默认取节点文本内容。")
        case .xpath:
            return tr("XPath 模式适合复杂 HTML 提取，例如 `//div[@class='answer']/text()`。提取结果默认按命中顺序换行拼接。")
        }
    }

    private func insertWorkflowVariable(_ token: String) {
        let source = workflow.requestBodyTemplate
        insertFailed = !templateEditor.insert(token, in: source) { selection in
            RequestTemplateRenderer.insertionRange(in: source, selection: selection)
        }
    }

    private var workflowVariableItems: [WorkflowVariableInsertItem] {
        [
            .init(title: tr("处理后文本"), token: "{{selection.processed.text}}"),
            .init(title: tr("原始文本"), token: "{{selection.rawText}}"),
            .init(title: tr("原始 JSON 负载"), token: "{{selection.rawJSON}}"),
            .init(title: tr("完整文本"), token: "{{selection.fullText}}"),
            .init(title: tr("完整 JSON 负载"), token: "{{selection.fullJSON}}"),
            .init(title: tr("检测语言"), token: "{{selection.processed.detectedLanguage}}"),
            .init(title: tr("文本分段"), token: "{{selection.processed.segments}}"),
            .init(title: tr("是否被归一化"), token: "{{selection.processed.wasNormalized}}"),
            .init(title: tr("应用名称"), token: "{{application.displayName}}"),
            .init(title: "Bundle Identifier", token: "{{application.bundleIdentifier}}"),
            .init(title: tr("工作流名称"), token: "{{workflow.name}}"),
            .init(title: tr("工作流 URL"), token: "{{workflow.url}}"),
        ]
    }
}

private struct WorkflowHeaderRow: View {
    @EnvironmentObject private var manager: CustomWorkflowManager
    @Binding var header: CustomWorkflowHeader
    let workflowID: UUID
    let endpoint: String
    @ViewState private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SettingsTextField(tr("Header 名称"), text: $header.name)
                Button(role: .destructive) { confirmDelete = true } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(tr("删除请求头"))
                .alert(tr("删除请求头和已保存的值？"), isPresented: $confirmDelete) {
                    Button(tr("删除"), role: .destructive) {
                        Task { await manager.removeHeader(header.id, from: workflowID) }
                    }
                    Button(tr("取消"), role: .cancel) {}
                }
            }
            SettingsFieldRow(tr("Header 值")) {
                CredentialEditor(
                    title: tr("Header 值"), reference: header.credential, endpoint: endpoint,
                    isPendingMigration: manager.isPendingMigration(header.credential)
                ) { value in
                    try await manager.setHeaderValue(value, headerID: header.id, workflowID: workflowID)
                }
            }
            if let issue = header.setupIssue {
                SettingsRequestWarning(message: issue)
            }
            if header.trimmedName.lowercased() == "authorization" {
                Text(tr("请输入完整值，含所需前缀，如 Bearer 和一个空格。"))
                    .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
            }
        }
    }
}

private struct WorkflowVariableInsertItem: Identifiable {
    var id: String { token }
    let title: String
    let token: String
}
