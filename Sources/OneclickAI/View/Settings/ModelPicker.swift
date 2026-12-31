import SwiftUI

/// Opening Settings or changing a preset does not contact a provider. The
/// current list lives only as long as its popover, even for the same provider.
struct ModelPicker: View {
    @Binding var service: AIServiceConfig
    var hasCredentialDraft = false
    @ViewState private var isPresented = false
    @ViewState private var lookup: Task<Void, Never>?
    @ViewState private var models = [String]()
    @ViewState private var query = ""
    @ViewState private var issue: String?
    @FocusState private var searching: Bool

    private var destination: String? {
        HTTPTransport.displayOrigin(service.endpointURLString)
    }

    var body: some View {
        HStack(spacing: 8) {
            TextField("Model", text: $service.model)
                .settingsInput(invalid: service.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                               service.openAIModelIssue != nil)
            Button(tr("查询模型")) {
                isPresented = true
                fetch()
            }
            .disabled(hasCredentialDraft || destination == nil || service.chatEndpointIssue != nil)
            .help(tr("向 \(destination ?? tr("配置的地址")) 发送一次 GET 请求。使用已保存的凭据，不发送文本。"))
            .popover(isPresented: $isPresented, arrowEdge: .bottom) {
                catalog
                    .onDisappear { reset() }
            }
        }
        .onChange(of: service) { _ in close() }
        .onChange(of: hasCredentialDraft) { _ in close() }
        .onDisappear { close() }
    }

    private var matches: [String] {
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return key.isEmpty ? models : models.filter { $0.localizedCaseInsensitiveContains(key) }
    }

    static func matchSummary(_ count: Int, total: Int) -> String {
        count == 0 ? tr("匹配 0 / \(total) · 按 Esc 关闭列表") : tr("匹配 \(count) / \(total) · 回车选择第一项")
    }

    private var catalog: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("可用模型")).font(.headline)
                Spacer()
                if lookup == nil {
                    Button(tr("刷新"), action: fetch)
                }
                Button(lookup == nil ? tr("关闭") : tr("取消"), action: close)
                    .keyboardShortcut(.cancelAction)
            }
            Text(destination ?? "").font(.caption).foregroundStyle(.secondary)
                .lineLimit(2).truncationMode(.middle)
            if lookup != nil {
                ProgressView(tr("正在查询模型…")).frame(maxWidth: .infinity, minHeight: 100)
            } else if let issue {
                Label(issue, systemImage: "exclamationmark.circle")
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled).padding(.vertical, 6)
            } else {
                let results = matches
                TextField(tr("搜索模型 ID"), text: $query)
                    .settingsInput(focus: $searching)
                    .onAppear { searching = true }
                    .onSubmit { if let first = results.first { choose(first) } }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(results, id: \.self) { model in
                            let selected = model.utf8.elementsEqual(service.model.utf8)
                            Button {
                                choose(model)
                            } label: {
                                HStack(spacing: 8) {
                                    Text(model).lineLimit(2).truncationMode(.middle)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                    if selected {
                                        Image(systemName: "checkmark").foregroundStyle(Color.settingsAccent)
                                    }
                                }
                                .padding(.vertical, 5).padding(.horizontal, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(model)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
                .overlay {
                    if results.isEmpty {
                        Text(tr("没有匹配的模型，仍可手动输入。")).foregroundStyle(.secondary)
                    }
                }
                .frame(height: 216)
                Text(Self.matchSummary(results.count, total: models.count))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16).frame(width: 380)
    }

    private func choose(_ id: String) {
        service.model = id
        close()
    }

    private func close() {
        isPresented = false
        reset()
    }

    private func reset() {
        lookup?.cancel()
        lookup = nil
        issue = nil
        models = []
        query = ""
    }

    private func fetch() {
        reset()
        let client = OpenAICompatibleService(config: service)
        lookup = Task {
            defer { if !Task.isCancelled { lookup = nil } }
            do {
                let result = try await client.availableModels()
                try Task.checkCancellation()
                models = result
            } catch {
                guard !Task.isCancelled else { return }
                if error is CredentialError || error is AIServiceError {
                    issue = error.localizedDescription
                } else {
                    issue = tr("无法连接到模型列表。请检查网络和地址，或手动输入模型 ID。")
                }
            }
        }
    }
}
