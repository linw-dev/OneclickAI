import SwiftUI

/// Only the name, destination and field paths leave this sheet. The preview
/// uses the production request template and projector with an empty endpoint.
struct HTTPActionDraft {
    var name = ""
    var address = ""
    var mapping = Mapping()

    struct Mapping: Equatable {
        @RequestString var sample = InterfaceLanguage.current == .english
            ? #"{"data":{"title":"Sign-in issue · Resolved","url":"https://issues.example.com/DEV-2048"}}"#
            : #"{"data":{"title":"登录故障 · 已解决","url":"https://issues.example.com/DEV-2048"}}"#
        @RequestString var display = "data.title"
        @RequestString var write = "data.url"

        func workflow(name: String = "", address: String = "") -> CustomWorkflow {
            CustomWorkflow(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                           endpointURL: address.trimmingCharacters(in: .whitespacesAndNewlines),
                           responseDisplayPath: display.trimmingCharacters(in: .whitespacesAndNewlines),
                           responseApplyPath: write.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        @MainActor func preview() async throws -> CustomWorkflowPreviewResult {
            let local = CustomWorkflowService(workflow: workflow())
            let selection = try SelectionSnapshot.manual("DEV-2048")
            let preview = try await local.simulate(selection: selection, response: sample)
            try preview.validateForExecution()
            return preview
        }
    }

    var configured: CustomWorkflow? {
        let workflow = mapping.workflow(name: name, address: address)
        guard !workflow.name.isEmpty, workflow.selectionSetupIssue == nil else { return nil }
        return workflow
    }
}

@MainActor
struct HTTPActionWizard: View {
    let create: (CustomWorkflow) -> Void
    @Environment(\.dismiss) private var dismiss
    @ViewState private var draft = HTTPActionDraft()
    @ViewState private var editor = NativeTextPane.Editor()
    @ViewState private var paths: [String] = []
    @ViewState private var finished: HTTPActionDraft.Mapping?
    @ViewState private var projected: CustomWorkflowPreviewResult?
    @ViewState private var failure: String?

    private var canSave: Bool {
        draft.configured != nil &&
            (draft.mapping.sample.isEmpty || (finished == draft.mapping && projected != nil))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text(tr("新建 HTTP 动作")).font(.system(size: 19, weight: .semibold))
                Spacer()
                Label(tr("本地预览"), systemImage: "lock").font(.callout).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    endpoint
                    Divider()
                    sample
                    HStack(spacing: 20) {
                        field(tr("显示字段"), fallback: tr("整包 JSON"), value: $draft.mapping.display)
                        field(tr("写回字段"), fallback: tr("沿用显示字段"), value: $draft.mapping.write)
                    }
                    preview
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24).padding(.vertical, 4)
            }
            Divider()
            HStack(spacing: 10) {
                Text(tr("创建后可编辑请求头、模板和快捷键。"))
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(tr("取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("创建动作")) {
                    guard canSave, !editor.isComposing, let action = draft.configured else { return }
                    create(action)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
            .padding(.horizontal, 24).padding(.vertical, 14)
        }
        .frame(width: 580, height: 526)
        .task(id: draft.mapping) { [mapping = draft.mapping] in
            // Avoid presenting an earlier response (including a canonically
            // equivalent Unicode spelling) while the user edits a field.
            finished = nil
            projected = nil
            failure = nil
            guard !mapping.sample.isEmpty else { return }
            do {
                try await Task.sleep(for: .milliseconds(120))
                let result = try await mapping.preview()
                guard !Task.isCancelled, mapping == draft.mapping else { return }
                projected = result
            } catch {
                guard !Task.isCancelled, mapping == draft.mapping else { return }
                failure = error.localizedDescription
            }
            finished = mapping
        }
        .task(id: RequestString(wrappedValue: draft.mapping.sample)) { [sample = draft.mapping.sample] in
            paths = []
            guard !sample.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            let suggestions = await WorkflowSampleFields.paths(in: sample)
            guard !Task.isCancelled else { return }
            paths = suggestions
        }
    }

    private var address: String { draft.address.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var endpoint: some View {
        VStack(alignment: .leading, spacing: 9) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                GridRow {
                    Text(tr("名称"))
                    TextField(tr("名称"), text: $draft.name, prompt: Text(tr("例如，查询工单")).foregroundColor(.secondary))
                        .accessibilityLabel(tr("名称")).settingsInput()
                }
                GridRow {
                    Text(tr("请求 URL"))
                    TextField(tr("请求 URL"), text: $draft.address,
                              prompt: Text(verbatim: "https://api.example.com/ticket").foregroundColor(.secondary))
                        .accessibilityLabel(tr("请求 URL"))
                        .settingsInput(invalid: EndpointNotice.isInvalid(address))
                }
            }
            EndpointNotice(address: address)
            HStack(spacing: 9) {
                Text(verbatim: "POST").font(.callout.monospaced().weight(.semibold)).foregroundStyle(Color.settingsAccent)
                Text(verbatim: #"{"text":{{selection.rawText}}}"#).font(.callout.monospaced()).textSelection(.enabled)
                Spacer()
                Text(tr("发送原始选区")).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var sample: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(tr("示例响应 · JSON")).fontWeight(.medium)
                Spacer()
                Button(tr("重置示例")) { draft.mapping = .init() }
                    .buttonStyle(.link)
                    .disabled(draft.mapping == .init())
            }
            NativeTextPane(text: draft.mapping.sample, monospaced: true, label: tr("示例响应 · JSON"),
                           pointSize: 12, inset: NSSize(width: 8, height: 8), editor: editor,
                           onEdit: { next in
                               // Pasting a different schema should not keep example-only paths.
                               if draft.mapping == .init(), next != draft.mapping.sample {
                                   draft.mapping.display = ""
                                   draft.mapping.write = ""
                               }
                               draft.mapping.sample = next
                           })
                .frame(maxWidth: .infinity).frame(height: 66)
                .settingsPane()
            Text(tr("可粘贴自己的响应。示例不会发送或保存，留空可跳过预览。"))
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private func field(_ title: String, fallback: String, value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).fontWeight(.medium)
            HStack(spacing: 4) {
                TextField(fallback, text: value)
                    .font(.callout.monospaced())
                    .settingsInput()
                    .accessibilityLabel(title)
                Menu {
                    Button(fallback) { value.wrappedValue = "" }
                    if !paths.isEmpty { Divider() }
                    ForEach(paths, id: \.self) { path in
                        Button { value.wrappedValue = path } label: { Text(verbatim: path) }
                    }
                } label: {
                    Image(systemName: "chevron.up.chevron.down")
                        .frame(width: 22, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(tr("选择\(title)"))
                .help(tr("选择\(title)"))
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var preview: some View {
        if draft.mapping.sample.isEmpty {
            Text(tr("填入示例响应")).foregroundStyle(.secondary).font(.callout)
        } else if finished == draft.mapping, let projected {
            HStack(alignment: .top, spacing: 14) {
                output(tr("结果窗口"), projected.displayText)
                Image(systemName: "arrow.right").foregroundStyle(.secondary).padding(.top, 18)
                output(tr("写回内容"), projected.applyText)
            }
            .padding(12)
            .settingsSurface()
        } else if finished == draft.mapping, let failure {
            Label(failure, systemImage: "exclamationmark.triangle")
                .lineLimit(3).font(.callout).foregroundStyle(.orange)
        } else {
            ProgressView().controlSize(.small)
        }
    }

    private func output(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(verbatim: String(text.prefix(256))).textSelection(.enabled).lineLimit(2)
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}
