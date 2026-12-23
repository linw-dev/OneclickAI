import SwiftUI

struct WorkflowTestSection: View {
    let workflow: CustomWorkflow
    @ObservedObject var model: WorkflowTestModel
    @ViewState private var confirmDelete = false

    private var offline: Bool { model.mode == .offline }
    private var origin: String? { HTTPTransport.displayOrigin(workflow.trimmedEndpointURL) }

    var body: some View {
        Section(tr("测试工作流")) {
            VStack(alignment: .leading, spacing: 10) {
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
                WorkflowSampleEditor(title: tr("测试文本"), text: $model.input)
                if offline {
                    WorkflowSampleEditor(title: tr("示例响应（留空只检查请求体）"), text: $model.sample)
                }
                HStack(spacing: 10) {
                    if model.isRunning {
                        ProgressView().controlSize(.small)
                        Button(tr("取消测试")) { model.reset() }
                    } else if offline {
                        Button(tr("本地预览")) { run() }
                        if model.sample.isEmpty {
                            Button(tr("填入示例响应")) {
                                model.sample = workflow.responseBodyMode == .json
                                    ? #"{"summary":"Design review","text":"Friday at 3 pm","error":null}"#
                                    : #"<section><p class="answer">Friday at 3 pm</p></section>"#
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
        .onChange(of: workflow) { _ in
            confirmDelete = false
            model.mode = .offline
        }
        .onDisappear { model.mode = .offline }
        .alert(tr("向 \(origin ?? "") 发送 DELETE 请求？"), isPresented: $confirmDelete) {
            Button(tr("取消"), role: .cancel) {}
            Button(tr("发送 DELETE"), role: .destructive) {
                if !offline, workflow.httpMethod == .delete, origin != nil { run() }
            }
        } message: {
            Text(tr("这会向配置的地址发出真实请求，可能永久删除服务器上的数据。"))
        }
    }

    private func run() { model.start(CustomWorkflowService(workflow: workflow)) }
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
