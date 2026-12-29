import Foundation

/// Only apply OpenAI's model names to OpenAI itself. Gateways and local
/// servers can use arbitrary aliases, even when configured with the same preset.
enum OpenAIChat {
    static func isOfficial(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) else { return false }
        return host == "api.openai.com" || host.hasSuffix(".api.openai.com")
    }

    static func isChatRoute(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" &&
            (url.path == "/v1/chat/completions" || url.path == "/v1/chat/completions/")
    }

    private static let transcription = [
        "gpt-transcribe", "gpt-live-transcribe", "gpt-realtime-whisper", "whisper-1",
        "gpt-4o-transcribe", "gpt-4o-mini-transcribe",
    ]
    private static let nonChat = [
        "gpt-image", "chatgpt-image", "dall-e", "sora", "gpt-live", "gpt-realtime",
        "gpt-4o-realtime", "gpt-4o-mini-realtime", "gpt-4o-mini-tts", "tts-1",
        "text-embedding", "text-moderation", "omni-moderation", "babbage-002", "davinci-002",
    ]

    enum UnsupportedModel {
        case transcription, other

        var message: String {
            switch self {
            case .transcription:
                tr("语音转写模型需要音频输入。OneclickAI 发送的是文本，请改用聊天模型，如 gpt-5.4-mini。")
            case .other:
                tr("此模型不支持文本聊天，请选择支持 Chat Completions 的模型，如 gpt-5.4-mini。")
            }
        }
    }

    // Keep unknown IDs selectable. New snapshots often add a date suffix.
    static func unsupportedModel(_ model: String) -> UnsupportedModel? {
        let id = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if transcription.contains(where: { id == $0 || id.hasPrefix($0 + "-") }) {
            return .transcription
        }
        if nonChat.contains(where: { id == $0 || id.hasPrefix($0 + "-") }) {
            return .other
        }
        return nil
    }
}

/// The user's exact origin and any deployment query are preserved. No other
/// endpoints are probed if the provider does not support a model list.
enum ModelCatalog {
    static let byteLimit = 4 * 1_024 * 1_024

    static func endpoint(for config: AIServiceConfig) throws -> URL {
        if let issue = config.chatEndpointIssue { throw AIServiceError.message(issue) }
        let address = config.endpointURLString
        guard var parts = HTTPTransport.endpointComponents(address) else {
            throw AIServiceError.message(tr("请检查地址、协议和端口。"))
        }
        var path = parts.percentEncodedPath
        if path.hasSuffix("/") { path.removeLast() }
        guard let suffix = AIServiceConfig.completionPaths.first(where: { path.hasSuffix($0) }) else {
            throw AIServiceError.message(tr("此地址无法查询模型，请手动输入模型 ID。"))
        }
        parts.percentEncodedPath = String(path.dropLast(suffix.count)) + "/models"
        guard let url = parts.url, CredentialReference(endpoint: address).matches(url.absoluteString) else {
            throw CredentialError.changedDestination
        }
        return url
    }

    static func identifiers(in data: Data, openAIChatOnly: Bool = false) throws -> [String] {
        guard data.count <= byteLimit else { throw HTTPTransport.responseTooLarge }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["error"] == nil || object["error"] is NSNull,
              let rows = (object["data"] ?? object["models"]) as? [Any] else {
            throw AIServiceError.message(tr("无法识别模型列表，请手动输入模型 ID。"))
        }
        var ids = Set<String>(), ambiguous = Set<String>()
        for (index, row) in rows.enumerated() {
            if index & 0xff == 0 { try Task.checkCancellation() }
            guard let entry = row as? [String: Any],
                  let id = (entry["id"] ?? entry["model"] ?? entry["name"]) as? String,
                  !id.isEmpty, id.utf8.count <= 512,
                  id.rangeOfCharacter(from: .controlCharacters) == nil,
                  id.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { continue }
            // The picker cannot distinguish canonically equivalent labels.
            // Keep exact repeats once and never guess between different IDs.
            let item = ids.insert(id)
            if !item.inserted && !item.memberAfterInsert.utf8.elementsEqual(id.utf8) {
                ambiguous.insert(id)
            }
            guard ids.count <= 10_000 else { throw HTTPTransport.responseTooLarge }
        }
        ids.subtract(ambiguous)
        if openAIChatOnly {
            ids = try ids.filter {
                try Task.checkCancellation()
                return OpenAIChat.unsupportedModel($0) == nil
            }
        }
        guard !ids.isEmpty else {
            throw AIServiceError.message(tr("没有可用的模型 ID。请检查权限，或手动输入。"))
        }
        return ids.sorted()
    }
}
