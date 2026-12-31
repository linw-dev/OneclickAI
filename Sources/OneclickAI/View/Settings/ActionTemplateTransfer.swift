import SwiftUI
import UniformTypeIdentifiers

/// Preview exactly the immutable template that will be saved or imported.
/// Model bindings and credentials are never consulted by the file panels.
@MainActor
struct ActionTemplateTransfer: View {
    let source: ActionTemplate?
    let imported: (ActionTemplate) -> Void
    @Environment(\.dismiss) private var dismiss
    @ViewState private var choosing = false
    @ViewState private var saving = false
    @ViewState private var file: URL?
    @ViewState private var review: Review?
    @ViewState private var confirmed = false
    @ViewState private var showJSON = false
    @ViewState private var problem: String?

    private var exporting: Bool { source != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(exporting ? tr("导出动作模板") : tr("导入动作模板"))
                    .font(.system(size: 19, weight: .semibold))
                Spacer()
                if !exporting {
                    Button(tr("选择 JSON 文件…")) {
                        file = nil
                        choosing = true
                    }
                }
            }
            Text(exporting
                 ? tr("只导出名称和指令或 HTTP 模板。地址、请求头、服务绑定和快捷键不会随配置导出。请检查正文是否含密钥或隐私信息。")
                 : tr("导入会创建独立动作，默认仅预览。选择供应商或填写服务地址后才能运行。此处不会发送请求。"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let review {
                content(review)
            } else if problem == nil && (file != nil || exporting) {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Label(tr("选择一个 OneclickAI 动作模板，最大 256 KiB。"), systemImage: "doc.text")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.callout)
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                if review != nil {
                    Toggle(isOn: $confirmed) {
                        Text(exporting ? tr("已核对内容，可以分享") : tr("已核对内容，信任此模板"))
                    }.toggleStyle(.checkbox)
                }
                Spacer(minLength: 0)
                Button(tr("取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(exporting ? tr("存储为…") : tr("导入为新动作")) {
                    guard let review, confirmed else { return }
                    if exporting {
                        saving = true
                    } else {
                        imported(review.template)
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(review == nil || !confirmed)
            }
        }
        .padding(24)
        .frame(width: 580, height: 474)
        .task(id: file) {
            guard source != nil || file != nil else { return }
            problem = nil
            do {
                let checked: Review
                if let source {
                    checked = try Review(source)
                } else if let file {
                    checked = try await Review.load(file)
                } else { return }
                guard !Task.isCancelled else { return }
                review = checked
            } catch {
                guard !Task.isCancelled else { return }
                problem = Self.message(for: error)
            }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.json]) { result in
            confirmed = false
            showJSON = false
            review = nil
            switch result {
            case .success(let url): file = url
            case .failure: problem = tr("无法读取所选文件。")
            }
        }
        .fileExporter(isPresented: $saving, document: review?.document, contentType: .json,
                      defaultFilename: "OneclickAI-Action") { result in
            switch result {
            case .success: dismiss()
            case .failure: problem = tr("未能保存模板，请检查文件位置和写入权限。")
            }
        }
    }

    @ViewBuilder private func content(_ review: Review) -> some View {
        let item = review.template
        let label = item.kind == .ai ? tr("指令内容") : tr("请求模板")
        HStack(spacing: 10) {
            Text(verbatim: item.http?.method.rawValue ?? "AI")
                .font(.system(.callout, design: .monospaced).weight(.semibold))
                .foregroundStyle(Color.settingsAccent)
            Text(verbatim: item.name).font(.headline).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            Picker(tr("预览"), selection: $showJSON) {
                Text(label).tag(false)
                Text(verbatim: "JSON").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        }
        if review.fullText {
            Label(tr("模板引用了全文。调用时会尝试读取并发送当前输入框的全部内容或相应字段。"),
                  systemImage: "exclamationmark.triangle")
                .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }
        if item.http?.method == .delete {
            Label(tr("此动作使用 DELETE。运行时可能删除远端数据。"), systemImage: "exclamationmark.triangle")
                .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }
        NativeTextPane(text: showJSON ? review.json : item.text, monospaced: true,
                       label: showJSON ? "JSON" : label, pointSize: 13, inset: NSSize(width: 10, height: 10))
            .id(showJSON)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.settingsLine))
    }

    private static func message(for error: Error) -> String {
        switch error as? ActionTemplate.Failure {
        case .size: tr("模板过大，最大 256 KiB。")
        case .version: tr("不支持此动作模板版本。")
        case .invalid: tr("模板格式无效或包含不允许的字段。请选择单个动作模板。")
        default: tr("无法读取所选文件。")
        }
    }

    private struct Review: Sendable {
        let template: ActionTemplate
        let document: TemplateDocument
        let json: String
        let fullText: Bool

        init(_ template: ActionTemplate) throws {
            let data = try template.encoded()
            self.template = template
            document = TemplateDocument(data)
            json = String(decoding: data, as: UTF8.self)
            fullText = template.makeWorkflow()?.requiresFullText == true
        }

        static func load(_ url: URL) async throws -> Self {
            try Self(ActionTemplate.read(url))
        }
    }

    private struct TemplateDocument: FileDocument {
        static var readableContentTypes: [UTType] { [.json] }
        let data: Data
        init(_ data: Data) { self.data = data }
        init(configuration: ReadConfiguration) throws {
            guard let bytes = configuration.file.regularFileContents else { throw ActionTemplate.Failure.file }
            data = try ActionTemplate.decode(bytes).encoded()
        }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
            FileWrapper(regularFileWithContents: data)
        }
    }
}
