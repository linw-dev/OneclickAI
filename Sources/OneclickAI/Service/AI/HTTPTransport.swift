import Foundation

enum HTTPTransport {
    // Reuse connections, never cookies or credentials, between invocations.
    static let shared = makeSession()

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

    static func endpoint(_ address: String) throws -> URL {
        guard let url = endpointComponents(address)?.url else {
            // URLs may contain secrets in their query string.
            throw AIServiceError.message(tr("请检查 HTTP 或 HTTPS 地址和端口。地址不能包含账号、密码、空格或 URL 片段。"))
        }
        return url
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
        guard !name.isEmpty, name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || punctuation.contains($0)) }),
              !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              !["host", "content-length", "transfer-encoding"].contains(name.lowercased()) else {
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
