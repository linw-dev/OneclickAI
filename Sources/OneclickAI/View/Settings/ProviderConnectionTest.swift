import SwiftUI

struct EndpointNotice: View {
    let address: String

    var body: some View {
        if let url = try? HTTPTransport.endpoint(address) {
            if url.scheme?.lowercased() == "http" {
                Label(tr("明文 HTTP 连接。仅建议用于可信的本机服务。"), systemImage: "lock.open")
                    .foregroundStyle(.orange).font(.caption)
            }
            if url.query != nil {
                Label(tr("URL 会保存在本机偏好设置。请将密钥放在专用密钥栏或请求头中。"),
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).font(.caption)
            }
        } else if !address.isEmpty {
            Label(tr("请检查地址、协议和端口。"), systemImage: "exclamationmark.circle")
                .foregroundStyle(.orange).font(.caption)
        }
    }
}

struct ProviderConnectionTest: View {
    let service: AIServiceConfig
    @ViewState private var task: Task<Void, Never>?
    @ViewState private var message: String?
    @ViewState private var connected = false

    private var host: String? { (try? HTTPTransport.endpoint(service.endpointURLString))?.host }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if service.chatEndpointIssue == nil {
                EndpointNotice(address: service.baseURL.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            HStack(spacing: 8) {
                if task != nil {
                    ProgressView().controlSize(.small)
                    Button(tr("取消测试"), action: reset)
                } else {
                    Button(tr("测试连接"), action: test)
                        .disabled(service.chatRequestIssue != nil)
                }
                if let message {
                    Label(message, systemImage: connected ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(connected ? Color.green : Color.orange)
                        .font(.callout).textSelection(.enabled)
                }
            }
            let address = host ?? tr("配置的地址")
            Text(tr("仅向 \(address) 发送一次固定的 ping 请求。使用已保存的凭据，可能产生费用。"))
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: service) { _ in reset() }
        .onDisappear { reset() }
    }

    private func reset() {
        task?.cancel()
        task = nil
        message = nil
        connected = false
    }

    private func test() {
        reset()
        let client = OpenAICompatibleService(config: service)
        task = Task {
            let start = ContinuousClock.now
            defer { if !Task.isCancelled { task = nil } }
            do {
                try await client.testConnection()
                try Task.checkCancellation()
                let elapsed = start.duration(to: .now).components
                let milliseconds = elapsed.seconds * 1_000 + elapsed.attoseconds / 1_000_000_000_000_000
                connected = true
                message = tr("模型响应成功 · \(milliseconds) ms")
            } catch {
                guard !Task.isCancelled else { return }
                message = error.localizedDescription
            }
        }
    }
}
