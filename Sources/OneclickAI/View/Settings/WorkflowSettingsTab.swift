import SwiftUI

struct CustomWorkflowSettingsTab: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    @ViewState private var selectedWorkflowID: UUID?
    @ViewState private var searchText = ""
    @ViewState private var hoveredWorkflowID: UUID?
    @ViewState private var confirmDelete = false

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: SettingsSidebarMetrics.sectionSpacing) {
                HStack(spacing: SettingsSidebarMetrics.controlRowSpacing) {
                    Button {
                        searchText = ""
                        let newWorkflow = CustomWorkflow(
                            name: tr("新工作流 \(customWorkflowManager.workflows.count + 1)")
                        )
                        customWorkflowManager.upsert(newWorkflow)
                        selectedWorkflowID = newWorkflow.id
                        appState.selectedWorkflowSettingsID = newWorkflow.id
                    } label: {
                        Label(tr("新增工作流"), systemImage: "plus")
                    }

                    Spacer()

                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label(tr("删除"), systemImage: "trash")
                    }
                    .disabled(selectedWorkflow == nil)
                    .alert(tr("删除当前工作流？"), isPresented: $confirmDelete) {
                        Button(tr("删除"), role: .destructive, action: removeSelectedWorkflow)
                        Button(tr("取消"), role: .cancel) {}
                    } message: {
                        Text(tr("同时移除相关快捷键和钥匙串中保存的请求头。"))
                    }
                }
                .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)

                SettingsSidebarSearchField(
                    placeholder: tr("搜索工作流名称、URL 或响应路径"),
                    text: $searchText
                )

                List {
                    ForEach(filteredWorkflows) { workflow in
                        SettingsSidebarSelectableContainer(
                            isSelected: selectedWorkflowID == workflow.id,
                            isHovered: hoveredWorkflowID == workflow.id
                        ) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(workflow.resolvedName)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Spacer(minLength: 6)
                                    Text(hotkeyManager.globalWorkflowShortcut(for: workflow.id) == nil ? tr("菜单调用") : tr("全局快捷键"))
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(hotkeyManager.globalWorkflowShortcut(for: workflow.id) == nil ? Color.secondary.opacity(0.10) : Color.green.opacity(0.12))
                                        )
                                        .foregroundStyle(hotkeyManager.globalWorkflowShortcut(for: workflow.id) == nil ? Color.secondary : Color.green)
                                }

                                Text(endpointSummary(for: workflow))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                Text(workflow.responseDisplayPath.isEmpty ? tr("显示字段：整包响应") : tr("显示字段：\(workflow.responseDisplayPath)"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedWorkflowID = workflow.id
                            appState.selectedWorkflowSettingsID = workflow.id
                        }
                        .onHover { hovering in
                            if hovering {
                                hoveredWorkflowID = workflow.id
                            } else if hoveredWorkflowID == workflow.id {
                                hoveredWorkflowID = nil
                            }
                        }
                    }
                }
                .overlay {
                    if filteredWorkflows.isEmpty {
                        SettingsEmptyStateView(
                            title: customWorkflowManager.workflows.isEmpty ? tr("暂无工作流") : tr("没有匹配的工作流"),
                            systemImage: customWorkflowManager.workflows.isEmpty ? "point.3.connected.trianglepath.dotted" : "magnifyingglass",
                            message: customWorkflowManager.workflows.isEmpty
                                ? tr("点击“新增工作流”，为当前选中文本配置自定义 URL、请求体模板与响应字段映射。")
                                : tr("请尝试调整搜索关键词。")
                        )
                    }
                }

                Text(tr("工作流会直接请求自定义 URL。可通过菜单栏调用，也可为它设置快捷键。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 280, idealWidth: 300, maxWidth: 340)

            Group {
                if let selectedWorkflowBinding {
                    CustomWorkflowConfigurationDetailView(workflow: selectedWorkflowBinding)
                        .id(selectedWorkflowID)
                } else {
                    SettingsEmptyStateView(
                        title: tr("请选择工作流"),
                        systemImage: "sidebar.left",
                        message: tr("左侧选择一个工作流后，可在右侧编辑 URL、请求体模板、全局快捷键和响应字段映射。")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(CredentialStatus(store: customWorkflowManager))
        .task {
            syncPreferredWorkflowSelection()
        }
        .onChange(of: customWorkflowManager.workflows) { _ in
            if customWorkflowManager.workflows.contains(where: { $0.id == selectedWorkflowID }) {
                return
            }
            selectedWorkflowID = filteredWorkflows.first?.id
        }
        .onChange(of: appState.selectedSettingsTab) { tab in
            guard tab == .workflows else { return }
            syncPreferredWorkflowSelection()
        }
        .onChange(of: appState.selectedWorkflowSettingsID) { _ in
            guard appState.selectedSettingsTab == .workflows else { return }
            syncPreferredWorkflowSelection()
        }
        .onChange(of: searchText) { _ in
            synchronizeSelectedWorkflow()
        }
    }

    private var filteredWorkflows: [CustomWorkflow] {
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
        guard let selectedWorkflowID else { return nil }
        return customWorkflowManager.workflows.first(where: { $0.id == selectedWorkflowID })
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
            selectedWorkflowID = filteredWorkflows.first?.id
            appState.selectedWorkflowSettingsID = selectedWorkflowID
        }
    }

    private func synchronizeSelectedWorkflow() {
        guard filteredWorkflows.contains(where: { $0.id == selectedWorkflowID }) else {
            selectedWorkflowID = filteredWorkflows.first?.id
            return
        }
    }

    private func syncPreferredWorkflowSelection() {
        if let preferredWorkflowID = appState.selectedWorkflowSettingsID,
           customWorkflowManager.workflows.contains(where: { $0.id == preferredWorkflowID }) {
            searchText = ""
            selectedWorkflowID = preferredWorkflowID
            return
        }

        if selectedWorkflowID == nil {
            selectedWorkflowID = customWorkflowManager.workflows.first?.id
        }
    }

    private func endpointSummary(for workflow: CustomWorkflow) -> String {
        let endpoint = workflow.trimmedEndpointURL
        if endpoint.isEmpty {
            return tr("\(workflow.httpMethod.displayName) · 未填写请求 URL")
        }
        return "\(workflow.httpMethod.displayName) · \(endpoint)"
    }
}

private struct CustomWorkflowConfigurationDetailView: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager
    @Binding var workflow: CustomWorkflow

    @ViewState private var testInputText = ""
    @ViewState private var renderedRequestBodyText = ""
    @ViewState private var previewDisplayText = ""
    @ViewState private var previewApplyText = ""
    @ViewState private var previewErrorText = ""
    @ViewState private var previewRawResponseText = ""
    @ViewState private var previewStatusMessage: String?
    @ViewState private var isTestingRequest = false

    private let preprocessor = SelectionPreprocessor()

    var body: some View {
        Form {
            Section {
                if let globalShortcutAssignment {
                    WorkflowGlobalShortcutRuleRow(
                        assignment: globalShortcutAssignment,
                    ) {
                        hotkeyManager.removeWorkflowShortcut(globalShortcutAssignment.id)
                    }
                } else {
                    Text(tr("可直接从菜单栏使用此工作流。全局快捷键和针对某个应用的快捷键均为可选。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                SettingsSectionActionHeader(
                    title: tr("全局调用快捷键"),
                    buttonHelp: tr("新增全局快捷键"),
                    disabledButtonHelp: tr("该工作流已配置全局快捷键"),
                    isButtonEnabled: globalShortcutAssignment == nil
                ) {
                    _ = hotkeyManager.addGlobalWorkflowShortcut(workflowID: workflow.id)
                }
            }

            Section(tr("基础配置")) {
                TextField(tr("工作流名称"), text: $workflow.name)
                TextField(tr("请求 URL"), text: $workflow.endpointURL)
                Picker(tr("请求方法"), selection: $workflow.httpMethod) {
                    ForEach(CustomWorkflowHTTPMethod.allCases, id: \.self) { method in
                        Text(method.displayName).tag(method)
                    }
                }
                Picker(tr("请求体类型"), selection: $workflow.requestBodyMode) {
                    ForEach(CustomWorkflowRequestBodyMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Picker(tr("响应解析方式"), selection: $workflow.responseBodyMode) {
                    ForEach(CustomWorkflowResponseBodyMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Toggle(tr("允许不安全 TLS（跳过证书校验）"), isOn: $workflow.allowsInsecureTLS)
                EndpointNotice(address: workflow.trimmedEndpointURL)
                if workflow.requiresFullText {
                    Label(tr("模板引用了全文。调用时会尝试读取并发送当前输入框的全部内容或相应字段。"), systemImage: "doc.text.magnifyingglass")
                        .font(.caption).foregroundStyle(.orange)
                }
                if workflow.allowsInsecureTLS {
                    Label(tr("无法验证服务器身份。选区和凭据可能泄露，请仅在受信任的测试环境使用。"), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                }

                Text(tr("工作流不绑定供应商，会直接把请求发往上方 URL。若需要鉴权或其他请求头，请在下方自定义请求头中自行添加；完成动作遵循通用页 / 应用页中的规则。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(tr("这些配置项决定了工作流如何发请求、如何解释响应：可覆盖 GET / POST、JSON / 纯文本 / Form URL Encoded、纯文本提取方式，以及是否允许连接自签名证书接口。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if workflow.customHeaders.isEmpty {
                    Text(tr("当前未配置自定义请求头。若目标接口需要 Authorization、Cookie、Origin 或其他 Header，请在这里自行添加。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(workflow.customHeaders) { header in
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

            Section(tr("请求体模板")) {
                VStack(alignment: .leading, spacing: 8) {
                    TextEditor(text: $workflow.requestBodyTemplate)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 220)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                        )

                    Text(requestBodyTemplatePrimaryHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(requestBodyTemplateSecondaryHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section(tr("一键插入变量")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 8)], spacing: 8) {
                    ForEach(workflowVariableItems) { item in
                        Button {
                            insertWorkflowVariable(item.token)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.callout.weight(.medium))
                                Text(item.token)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text(tr("点击即可把变量插入到请求体模板末尾，方便快速组装请求内容。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(tr("响应映射")) {
                if workflow.responseBodyMode == .json {
                    TextField(tr("结果窗口显示字段路径（留空则显示整包 JSON）"), text: $workflow.responseDisplayPath)
                    TextField(tr("写回 / 增添字段路径（留空则沿用显示字段）"), text: $workflow.responseApplyPath)
                    TextField(tr("错误字段路径（可选）"), text: $workflow.responseErrorPath)

                    Text(tr("路径支持 `data.answer`、`result.output.text`、`choices[0].message.content` 这类点路径与数组下标写法。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Picker(tr("纯文本提取方式"), selection: $workflow.responseTextExtractionMode) {
                        ForEach(CustomWorkflowTextExtractionMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    if workflow.responseTextExtractionMode == .fullText {
                        Text(tr("当前会直接使用整段响应文本；结果窗口显示、写回和错误提示都不再配置单独表达式。"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        TextField(responseDisplayExpressionPlaceholder, text: $workflow.responseDisplayPath)
                        TextField(responseApplyExpressionPlaceholder, text: $workflow.responseApplyPath)
                        TextField(responseErrorExpressionPlaceholder, text: $workflow.responseErrorPath)
                    }

                    Text(responseTextExtractionHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section(tr("测试请求 / 预览响应字段映射")) {
                VStack(alignment: .leading, spacing: 8) {
                    TextEditor(text: $testInputText)
                        .frame(minHeight: 96)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                        )

                    HStack {
                        Button(isTestingRequest ? tr("测试中…") : tr("测试请求")) {
                            Task {
                                await runWorkflowPreview()
                            }
                        }
                        .disabled(isTestingRequest)

                        if let previewStatusMessage {
                            Text(previewStatusMessage)
                                .font(.caption)
                                .foregroundStyle(previewStatusMessage == tr("测试成功") ? Color.green : Color.secondary)
                        }
                    }

                    Text(previewHelpText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !renderedRequestBodyText.isEmpty {
                    WorkflowPreviewBlock(title: tr("渲染后的请求体"), text: renderedRequestBodyText)
                }

                if !previewRawResponseText.isEmpty {
                    WorkflowPreviewBlock(title: tr("原始响应"), text: previewRawResponseText)
                }

                if !previewDisplayText.isEmpty || !previewApplyText.isEmpty || !previewErrorText.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        WorkflowMappedValueRow(
                            title: tr("显示字段"),
                            path: workflow.responseDisplayPath,
                            value: previewDisplayText
                        )
                        WorkflowMappedValueRow(
                            title: tr("写回字段"),
                            path: workflow.responseApplyPath,
                            value: previewApplyText
                        )
                        WorkflowMappedValueRow(
                            title: tr("错误字段"),
                            path: workflow.responseErrorPath,
                            value: previewErrorText
                        )
                    }
                    .padding(.top, 2)
                }
            }
        }
        .formStyle(.grouped)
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

    private var previewHelpText: String {
        switch workflow.responseBodyMode {
        case .json:
            return tr("使用上方测试文本模拟“当前选中文本”，实际发起一次请求，并展示原始响应与 display / apply / error 字段映射结果。")
        case .plainText:
            return tr("使用上方测试文本模拟“当前选中文本”，实际发起一次请求，并按当前纯文本提取方式预览 display / apply / error 的结果。")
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
        let trimmedTemplate = workflow.requestBodyTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTemplate.isEmpty {
            workflow.requestBodyTemplate = token
            return
        }

        workflow.requestBodyTemplate += workflow.requestBodyTemplate.hasSuffix("\n") ? token : "\n\(token)"
    }

    private func makePreviewSelection() -> SelectionSnapshot {
        let rawText = testInputText.trimmingCharacters(in: .whitespacesAndNewlines)
        // Testing a workflow must not disclose another app's identity.
        let application = FrontmostApplicationInfo(
            displayName: "Example Editor", bundleIdentifier: "test.example.editor", processIdentifier: 0
        )

        return .init(
            application: application,
            rawText: rawText,
            fullText: rawText,
            processed: preprocessor.prepare(rawText),
            focusedElement: nil,
            selectedRange: nil,
            selectionBounds: nil,
            insertionBounds: nil,
            capturedAt: Date(),
            autoSelectedMode: nil
        )
    }

    private func runWorkflowPreview() async {
        isTestingRequest = true
        defer { isTestingRequest = false }

        let service = CustomWorkflowService(workflow: workflow)
        let selection = makePreviewSelection()

        previewStatusMessage = nil
        previewDisplayText = ""
        previewApplyText = ""
        previewErrorText = ""
        previewRawResponseText = ""

        do {
            renderedRequestBodyText = try service.renderRequestBody(selection: selection)
            let preview = try await service.preview(selection: selection)
            renderedRequestBodyText = preview.requestBodyText
            previewDisplayText = preview.displayText
            previewApplyText = preview.applyText
            previewErrorText = preview.errorText ?? ""
            previewRawResponseText = preview.rawResponseText
            previewStatusMessage = tr("测试成功")
        } catch {
            if renderedRequestBodyText.isEmpty {
                renderedRequestBodyText = (try? service.renderRequestBody(selection: selection)) ?? ""
            }
            previewRawResponseText = error.localizedDescription
            previewStatusMessage = tr("测试失败：\(error.localizedDescription)")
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

private struct WorkflowPreviewBlock: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView {
                Text(text)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(minHeight: 80, maxHeight: 180)
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
            )
        }
    }
}

private struct WorkflowHeaderRow: View {
    @EnvironmentObject private var manager: CustomWorkflowManager
    @Binding var header: CustomWorkflowHeader
    let workflowID: UUID
    let endpoint: String
    @ViewState private var confirmDelete = false

    var body: some View {
        SettingsRuleCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField(tr("Header 名称"), text: $header.name)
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
                CredentialEditor(title: tr("Header 值"), reference: header.credential, endpoint: endpoint) { value in
                    try await manager.setHeaderValue(value, headerID: header.id, workflowID: workflowID)
                }
                if header.trimmedName.lowercased() == "authorization" {
                    Text(tr("请输入完整值，含所需前缀，如 Bearer 和一个空格。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct WorkflowMappedValueRow: View {
    let title: String
    let path: String
    let value: String

    var body: some View {
        SettingsRuleCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.headline)
                    Text(path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("留空 = 默认") : path)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(value.isEmpty ? tr("未命中或未配置") : value)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(value.isEmpty ? .secondary : .primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct WorkflowVariableInsertItem: Identifiable {
    let id = UUID()
    let title: String
    let token: String
}
