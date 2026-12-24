import Foundation

enum HTTPTransport {
    // Reuse connections, never cookies or credentials, between invocations.
    static let shared = makeSession()
    static let bodyLimit = 8 * 1_024 * 1_024

    static func makeSession(delegate: URLSessionDelegate? = nil) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 120
        configuration.timeoutIntervalForResource = 120
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpMaximumConnectionsPerHost = 12
        return URLSession(configuration: configuration, delegate: delegate ?? EndpointDelegate(), delegateQueue: nil)
    }

    /// Reject unsuccessful responses before consuming an error page. Count
    /// decoded bytes as well, since length can be absent or refer to compressed data.
    static func readBody(
        for request: URLRequest, in session: URLSession, limit: Int = bodyLimit,
        validate: @escaping @Sendable (HTTPURLResponse) throws -> Void
    ) async throws -> Data {
        try Task.checkCancellation()
        guard limit >= 0 else { throw responseTooLarge }
        // Task delegates require a foreground session. Only a serial queue
        // guarantees callback order. Keep the iterator for other sessions.
        guard session.delegateQueue.maxConcurrentOperationCount == 1, session.delegate != nil,
              session.configuration.identifier == nil else {
            return try await readBytes(for: request, in: session, limit: limit, validate: validate)
        }

        // Buffer chunks in the delegate, never in an unbounded async queue.
        let (response, result) = AsyncThrowingStream<Data, Error>.makeStream(bufferingPolicy: .bufferingOldest(1))
        let task = session.dataTask(with: request)
        task.delegate = BodyReceiver(limit: limit, validate: validate, result: result)
        defer { task.cancel() }
        try Task.checkCancellation()
        task.resume()
        var iterator = response.makeAsyncIterator()
        let data = try await iterator.next()
        try Task.checkCancellation()
        guard let data else { throw AIServiceError.invalidResponse }
        return data
    }

    private static func readBytes(
        for request: URLRequest, in session: URLSession, limit: Int,
        validate: @Sendable (HTTPURLResponse) throws -> Void
    ) async throws -> Data {
        let (bytes, response) = try await session.bytes(for: request)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw AIServiceError.invalidResponse }
        try validate(http)
        guard http.expectedContentLength <= Int64(limit) else { throw responseTooLarge }
        var buffer = [UInt8]()
        buffer.reserveCapacity(min(limit, max(0, Int(http.expectedContentLength))))
        for try await byte in bytes {
            guard buffer.count < limit else { throw responseTooLarge }
            if buffer.count & 0x3fff == 0 { try Task.checkCancellation() }
            buffer.append(byte)
        }
        try Task.checkCancellation()
        return Data(buffer)
    }

    static var responseTooLarge: AIServiceError {
        .message(tr("响应超过大小限制，已停止读取。请缩短输入或减小服务端返回的数据量。"))
    }

    static func endpoint(_ address: String) throws -> URL {
        guard let url = endpointComponents(address)?.url else {
            // URLs may contain secrets in their query string.
            throw AIServiceError.message(tr("请检查 HTTP 或 HTTPS 地址和端口。地址不能包含账号、密码、空格或 URL 片段。"))
        }
        return url
    }

    /// Show where text will go without revealing paths or query values.
    static func displayOrigin(_ address: String) -> String? {
        guard let url = try? endpoint(address), let host = url.host, let scheme = url.scheme else { return nil }
        let port = url.port.map { ":\($0)" } ?? ""
        return scheme.lowercased() + "://" + host + port
    }

    /// Validate the input before Foundation can silently escape spaces or backslashes.
    static func endpointComponents(_ address: String) -> URLComponents? {
        let forbidden = CharacterSet.controlCharacters.union(.whitespacesAndNewlines)
        guard address.rangeOfCharacter(from: forbidden) == nil,
              !address.contains("\\"),
              let components = URLComponents(string: address),
              let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = components.host, !host.isEmpty,
              host.rangeOfCharacter(from: forbidden) == nil,
              !host.contains(where: { "/@?#\\".contains($0) }),
              components.user == nil, components.password == nil, components.fragment == nil else { return nil }

        // An empty or overflowing port can otherwise look like an omitted port.
        let authority = address.dropFirst(scheme.count + 3).prefix(while: { !"/?#".contains($0) })
        if authority.contains(":"), !authority.hasSuffix("]") {
            guard let port = components.port, (1...65_535).contains(port) else { return nil }
        }
        return components
    }

    static func validateHeader(name: String, value: String) throws {
        let punctuation = "!#$%&'*+-.^_\u{60}|~"
        guard !["host", "content-length", "transfer-encoding"].contains(name.lowercased()) else {
            throw AIServiceError.message(tr("Host、Content-Length 和 Transfer-Encoding 由系统管理。请改用其他请求头名称。"))
        }
        guard !name.isEmpty, name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || punctuation.contains($0)) }),
              !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw AIServiceError.message(tr("请求头无效，请检查 Header 名称、值和换行符。"))
        }
    }
}

/// Never forward a private selection or a custom API header to a redirect target.
class EndpointDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Owned by a single URLSession task. Its serial delegate queue is the only
/// writer. Deliver one complete result, even if cancellation follows a failure.
private final class BodyReceiver: EndpointDelegate, URLSessionDataDelegate, @unchecked Sendable {
    private let limit: Int
    private let validate: @Sendable (HTTPURLResponse) throws -> Void
    private var result: AsyncThrowingStream<Data, Error>.Continuation?
    private var buffer: Data?

    init(limit: Int, validate: @escaping @Sendable (HTTPURLResponse) throws -> Void,
         result: AsyncThrowingStream<Data, Error>.Continuation) {
        self.limit = limit
        self.validate = validate
        self.result = result
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        do {
            guard result != nil, buffer == nil, let http = response as? HTTPURLResponse else {
                throw AIServiceError.invalidResponse
            }
            try validate(http)
            guard http.expectedContentLength <= Int64(limit) else { throw HTTPTransport.responseTooLarge }
            buffer = Data(capacity: max(0, Int(http.expectedContentLength)))
            completionHandler(.allow)
        } catch {
            finish(error)
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let count = buffer?.count else { return }
        guard data.count <= limit - count else {
            finish(HTTPTransport.responseTooLarge)
            dataTask.cancel()
            return
        }
        buffer?.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        finish(error)
    }

    private func finish(_ error: Error?) {
        guard let result else { return }
        self.result = nil
        defer { buffer = nil }
        if let error { return result.finish(throwing: error) }
        guard let buffer else { return result.finish(throwing: AIServiceError.invalidResponse) }
        result.yield(buffer)
        result.finish()
    }
}
