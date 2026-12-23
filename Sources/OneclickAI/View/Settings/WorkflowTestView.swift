import SwiftUI

struct WorkflowTestView: View {
    @Binding var workflow: CustomWorkflow
    @ObservedObject var model: WorkflowTestModel
    @ViewState private var confirmDelete = false
    @ViewState private var followResult = false

    private var offline: Bool { model.offlineOnly || model.mode == .offline }
    private var origin: String? { HTTPTransport.displayOrigin(workflow.trimmedEndpointURL) }
    private enum Anchor { case controls }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !model.offlineOnly { modeSelection }
                    WorkflowSampleEditor(title: tr("测试文本"), text: $model.input)
                    if offline {
                        WorkflowSampleEditor(title: tr("示例响应（留空只检查请求体）"), text: $model.sample)
                        if workflow.responseBodyMode == .json, !model.sample.isEmpty {
                            WorkflowFieldMenus(workflow: $workflow, sample: model.sample, revision: model.sampleRevision)
                        }
                    }
                    actions.id(Anchor.controls)
                    outputs
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                .padding(.trailing, 3)
            }
            .task(id: model.completedRuns) {
                guard followResult, model.status != nil else { return }
                followResult = false
                // Leave the empty-state demo at the top. After an explicit
                // run, keep the pressed button and feedback on screen.
                await Task.yield()
                guard !Task.isCancelled else { return }
                reader.scrollTo(Anchor.controls, anchor: UnitPoint(x: 0.5, y: 0.20))
            }
        }
        .onChange(of: workflow) { _ in
            confirmDelete = false
            model.mode = .offline
        }
        .onDisappear {
            if model.isRunning || model.mode == .live { model.mode = .offline }
        }
        .alert(tr("向 \(origin ?? "") 发送 DELETE 请求？"), isPresented: $confirmDelete) {
            Button(tr("取消"), role: .cancel) {}
            Button(tr("发送 DELETE"), role: .destructive) {
                if !offline, workflow.httpMethod == .delete, origin != nil { run() }
            }
        } message: {
            Text(tr("这会向配置的地址发出真实请求，可能永久删除服务器上的数据。"))
        }
    }

    @ViewBuilder
    private var modeSelection: some View {
        Picker(tr("测试方式"), selection: $model.mode) {
            Text(tr("本地预览")).tag(WorkflowTestModel.Mode.offline)
            Text(tr("实际请求")).tag(WorkflowTestModel.Mode.live)
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .frame(maxWidth: 320)
        if offline {
            Label(tr("只在本机检查模板和响应映射，不联网或读取钥匙串。"), systemImage: "lock.fill")
                .foregroundStyle(.secondary).font(.callout)
        } else {
            Label(tr("请求会使用已保存的请求头，可能产生费用或修改远端数据。取消无法撤回已发送的请求。"),
                  systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange).font(.callout)
            if let origin {
                Text(verbatim: workflow.httpMethod.rawValue + "  " + origin)
                    .font(.callout.monospaced()).textSelection(.enabled)
            } else {
                Text(tr("请检查地址、协议和端口。")).foregroundStyle(.orange)
            }
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if model.isRunning {
                    ProgressView().controlSize(.small)
                    Button(tr("取消测试")) { model.reset() }
                } else if offline {
                    Button(tr("本地预览")) { run() }
                    if model.sample.isEmpty {
                        Button(tr("填入示例响应")) {
                            model.sample = workflow.responseBodyMode == .json ? WorkflowExample.json : WorkflowExample.html
                        }
                    }
                } else {
                    Button(tr("发送一次 \(workflow.httpMethod.rawValue) 请求")) {
                        if workflow.httpMethod == .delete { confirmDelete = true } else { run() }
                    }
                    .disabled(origin == nil)
                    if model.rawResponse != nil {
                        Button(tr("用此响应离线调试")) { model.useResponseLocally() }
                    }
                }
            }
            if let status = model.status {
                Label(status, systemImage: model.failed ? "exclamationmark.circle" : "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(model.failed ? Color.orange : .green)
                    .textSelection(.enabled)
            }
        }
    }

    @ViewBuilder
    private var outputs: some View {
        if let body = model.requestBody {
            WorkflowTestOutput(title: tr("渲染后的请求体"), text: body.isEmpty ? tr("无请求体") : body)
        }
        if !offline, let raw = model.rawResponse {
            WorkflowTestOutput(title: tr("原始响应"), text: raw)
        }
        if let response = model.response {
            WorkflowTestOutput(title: tr("显示字段"), text: response.displayText)
            WorkflowTestOutput(title: tr("写回字段"), text: response.applyText)
            if let error = response.errorText, !error.isEmpty {
                WorkflowTestOutput(title: tr("错误字段"), text: error)
            }
        }
    }

    private func run() {
        followResult = true
        model.start(CustomWorkflowService(workflow: workflow))
    }
}

/// The menus are generated from an explicit local sample. Switching fields
/// stores only a normal workflow path and never starts a network request.
private struct WorkflowFieldMenus: View {
    @Binding var workflow: CustomWorkflow
    let sample: String
    let revision: Int
    @ViewState private var paths = [String]()
    @ViewState private var resolved: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if resolved == revision, !paths.isEmpty {
                HStack(spacing: 12) {
                    field(tr("显示字段"), fallback: tr("整包 JSON"), selection: $workflow.responseDisplayPath)
                    field(tr("写回字段"), fallback: tr("沿用显示字段"), selection: $workflow.responseApplyPath)
                    field(tr("错误字段"), fallback: tr("不检查"), selection: $workflow.responseErrorPath)
                }
            }
        }
        .task(id: revision) {
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            let matches = await WorkflowSampleFields.paths(in: sample)
            guard !Task.isCancelled else { return }
            paths = matches
            resolved = revision
        }
    }

    private func field(_ title: String, fallback: String, selection: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Picker(title, selection: selection) {
                Text(fallback).tag("")
                let chosen = selection.wrappedValue
                if !chosen.isEmpty && !paths.contains(chosen) {
                    Text(verbatim: chosen).tag(chosen)
                }
                Divider()
                ForEach(paths, id: \.self) { path in Text(verbatim: path).tag(path) }
            }
            .lineLimit(1)
            .labelsHidden()
            .help(selection.wrappedValue.isEmpty ? fallback : selection.wrappedValue)
            .accessibilityLabel(title)
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}

private struct WorkflowSampleEditor: View {
    let title: String
    @Binding var text: String
    @ViewState private var editor = NativeTextPane.Editor()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            NativeTextPane(text: text, monospaced: true, label: title, pointSize: 12,
                           inset: NSSize(width: 7, height: 9), editor: editor, onEdit: { text = $0 })
                .frame(height: 80)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.2)))
        }
    }
}

private struct WorkflowTestOutput: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if text.utf8.count > 512 {
                NativeTextPane(text: text, monospaced: true, label: title, pointSize: 12,
                               inset: NSSize(width: 7, height: 9))
                    .frame(height: 140)
            } else {
                Text(verbatim: text).font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
