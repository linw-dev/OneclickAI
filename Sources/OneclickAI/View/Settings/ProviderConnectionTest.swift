import SwiftUI

struct EndpointNotice: View {
    let address: String

    static func isInvalid(_ address: String) -> Bool {
        !address.isEmpty && (try? HTTPTransport.endpoint(address)) == nil
    }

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

extension AIServiceConfig {
    /// A successful manual test still applies when the provider is subsequently
    /// enabled, renamed or reordered. The probe never sends parameter templates.
    var connectionTestInputs: Self {
        var input = self
        input.isEnabled = false
        input.displayName = ""
        input.priority = 0
        input.modelParameters = []
        return input
    }
}

/// Session only. The list never probes a provider or reads the Keychain.
enum ProviderConnectionOutcome: Equatable {
    case passed(milliseconds: Int64)
    case failed

    var passed: Bool {
        if case .passed = self { return true }
        return false
    }

    var label: String {
        switch self {
        case .passed(let milliseconds): tr("模型响应成功 · \(milliseconds) ms")
        case .failed: tr("测试失败")
        }
    }
}

struct ProviderConnectionTest: View {
    let service: AIServiceConfig
    let hasCredentialDraft: Bool
    @ViewState private var task: Task<Void, Never>?
    @ViewState private var message: String?
    @Binding var outcome: ProviderConnectionOutcome?

    private var address: String {
        HTTPTransport.displayOrigin(service.endpointURLString) ?? tr("配置的地址")
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                status.font(.system(size: 13, weight: .medium))
                Text(tr("仅向 \(address) 发送一次固定的 ping 请求。使用已保存的凭据，可能产生费用。"))
                    .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if task != nil {
                Button(tr("取消测试"), action: reset)
            } else {
                Button(tr("测试连接"), action: test)
                    .fixedSize()
                    .buttonStyle(SettingsActionStyle(prominent: true))
                    .disabled(service.setupIssue != nil || hasCredentialDraft)
            }
        }
        .padding(.vertical, 14)
        .onChange(of: service.connectionTestInputs) { _ in reset() }
        .onChange(of: hasCredentialDraft) { _ in cancel() }
        .onDisappear { cancel() }
    }

    @ViewBuilder private var status: some View {
        if hasCredentialDraft {
            Label(tr("请先保存或清除 API Key 输入"), systemImage: "key")
        } else if service.setupIssue != nil {
            Label(tr("请检查配置"), systemImage: "exclamationmark.circle")
        } else if task != nil {
            HStack {
                ProgressView().controlSize(.small)
                Text(tr("正在测试…"))
            }
        } else if let outcome {
            Label(message ?? outcome.label, systemImage: outcome.passed ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(outcome.passed ? Color.green : Color.orange)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        } else {
            HStack(spacing: 9) {
                Image(systemName: "waveform.path.ecg").foregroundStyle(Color.settingsAccent).frame(width: 18)
                Text(tr("尚未测试"))
            }
        }
    }

    private func reset() {
        cancel()
        outcome = nil
    }

    private func cancel() {
        task?.cancel()
        task = nil
        message = nil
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
                outcome = .passed(milliseconds: milliseconds)
            } catch {
                guard !Task.isCancelled else { return }
                outcome = .failed
                message = error.localizedDescription
            }
        }
    }
}
