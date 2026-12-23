import Foundation

/// Never hold an error page. It can echo prompts, API keys or the request URL.
struct ProviderHTTPFailure: Error {
    static let transient: Set<Int> = [408, 429, 500, 502, 503, 504]
    private static let backoff: [TimeInterval] = [0.35, 0.90]
    private static let longestAutomaticDelay: TimeInterval = 5

    let status: Int
    let retryAfter: TimeInterval?

    static func validate(_ response: HTTPURLResponse) throws {
        guard !(200..<300).contains(response.statusCode) else { return }
        let retryAfter = response.value(forHTTPHeaderField: "Retry-After")
        throw Self(status: response.statusCode, retryAfter: parseRetryAfter(retryAfter))
    }

    /// RFC 9110 delay-seconds or HTTP-date. Avoid interpreting a very large
    /// delay as an invalid header and retrying before the indicated time.
    static func parseRetryAfter(_ value: String?, now: Date = Date()) -> TimeInterval? {
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if raw.utf8.allSatisfy({ (48...57).contains($0) }) {
            return TimeInterval(raw) ?? .infinity
        }
        guard raw.utf8.count <= 64 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE',' dd MMM yyyy HH':'mm':'ss 'GMT'"
        return formatter.date(from: raw).map { max(0, $0.timeIntervalSince(now)) }
    }

    /// The transient budget is shared by all schema/stream compatibility
    /// attempts. Long delays belong to the user, not a background resubmission.
    func delay(forRetry index: Int) -> Duration? {
        guard Self.transient.contains(status), Self.backoff.indices.contains(index) else { return nil }
        let wait = max(Self.backoff[index], retryAfter ?? 0)
        guard wait <= Self.longestAutomaticDelay else { return nil }
        return .seconds(wait)
    }

    var userFacing: AIServiceError {
        let hint = switch status {
        case 300..<400: tr("出于隐私考虑未跟随重定向，请将 Base URL 改为最终地址。")
        case 400, 422: tr("请检查模型名称、流式输出或 Structured Output 兼容性。")
        case 401, 403: tr("请确认 API Key 已保存，并检查 Header 和模型权限。")
        case 404: tr("请确认 Base URL 和模型名称。")
        case 413: tr("输入过长。请缩短文本，或选择支持更长上下文的模型。")
        case 429: tr("请求过于频繁或额度不足。")
        case 408, 500, 502, 503, 504: tr("服务暂时不可用，请稍后重试。")
        default: tr("未收到可用的响应，请检查接口和网络。")
        }
        if let retryAfter, retryAfter > Self.longestAutomaticDelay, retryAfter <= 86_400 {
            return .httpError(status, hint + " " + tr("请至少等待 \(Int(retryAfter.rounded(.up))) 秒。"))
        }
        return .httpError(status, hint)
    }
}
