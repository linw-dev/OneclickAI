import Foundation
#if canImport(FoundationModels) && arch(arm64)
import FoundationModels
#endif

/// Kept separate from HTTP providers. An unavailable local model can never
/// silently send a draft or the Agent's instructions to a remote endpoint.
enum DeviceModelStatus: Equatable, Sendable {
    case checking, available, needsOS, needsSDK, unsupported, disabled, preparing, unavailable

    var hint: String {
        switch self {
        case .checking: tr("正在检查本机模型…")
        case .available: tr("使用 Apple 本机模型，工作台不记录历史")
        case .needsOS: tr("本机模型需要 macOS 26 或更高版本。仍可使用本地工具。")
        case .needsSDK: tr("此构建未包含 Foundation Models。请使用 macOS 26 或更新版本的 SDK 重新编译。")
        case .unsupported: tr("此 Mac 不支持 Apple 智能。仍可使用本地工具。")
        case .disabled: tr("如需本机模型，请在系统设置中开启 Apple 智能，然后重新检查。")
        case .preparing: tr("系统正在准备本机模型，请稍后重新检查。")
        case .unavailable: tr("本机模型暂不可用，请稍后重新检查。")
        }
    }
}

protocol DeviceTextModel: Sendable {
    func status() async -> DeviceModelStatus
    func generate(
        text: String, agent: AIAgent,
        onPreview: @escaping @MainActor @Sendable (String) -> Void
    ) async throws -> String
}

struct AppleTextModel: DeviceTextModel {
    func status() async -> DeviceModelStatus {
        #if !arch(arm64)
        return .unsupported
        #else
        guard #available(macOS 26, *) else { return .needsOS }
        #if canImport(FoundationModels)
        switch SystemLanguageModel.default.availability {
        case .available: return .available
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return .unsupported
            case .appleIntelligenceNotEnabled: return .disabled
            case .modelNotReady: return .preparing
            @unknown default: return .unavailable
            }
        }
        #else
        return .needsSDK
        #endif
        #endif
    }

    func generate(
        text: String, agent: AIAgent,
        onPreview: @escaping @MainActor @Sendable (String) -> Void
    ) async throws -> String {
        let state = await status()
        try Task.checkCancellation()
        guard state == .available else { throw AIServiceError.message(state.hint) }

        #if canImport(FoundationModels) && arch(arm64)
        if #available(macOS 26, *) {
            // A fresh on-device session per explicit run. No tools, shared
            // transcript, prewarming, Private Cloud Compute or provider fallback.
            let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: agent.systemPrompt)
            let options = GenerationOptions(
                temperature: agent.temperatureEnabled ? max(0, min(1, agent.temperature)) : nil,
                maximumResponseTokens: agent.maxTokensEnabled ? max(1, agent.maxTokens) : nil
            )
            var current = ""
            var lastPreview: ContinuousClock.Instant?
            do {
                for try await snapshot in session.streamResponse(to: text, options: options) {
                    try Task.checkCancellation()
                    // Apple's snapshots are cumulative, unlike SSE deltas.
                    current = snapshot.content
                    let now = ContinuousClock.now
                    if let lastPreview, now - lastPreview < .milliseconds(33) { continue }
                    lastPreview = now
                    await onPreview(current)
                }
            } catch {
                try Task.checkCancellation()
                // A framework error may describe prompt content. Keep the message local and generic.
                throw AIServiceError.message(tr("本机生成未完成。请缩短输入，或检查系统支持的语言和 Apple 智能状态。"))
            }
            try Task.checkCancellation()
            guard !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw AIServiceError.emptyResponse
            }
            return current
        }
        #endif
        throw AIServiceError.message(DeviceModelStatus.unavailable.hint)
    }
}
