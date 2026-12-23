import Foundation

struct CLIProxyService {
    static let defaultBaseURL = "http://127.0.0.1:8317/v1"
    static let recommendedModel = "gemini-2.5-flash"

    static func preset(priority: Int = 0) -> AIServiceConfig {
        var config = AIServiceConfig.preset(kind: .cliProxyAPI, priority: priority)
        config.displayName = "CLIProxyAPI"
        config.baseURL = defaultBaseURL
        config.model = recommendedModel
        config.supportsStructuredOutput = false
        config.streamResponses = true
        return config
    }
}

typealias CLIPProxyService = CLIProxyService
