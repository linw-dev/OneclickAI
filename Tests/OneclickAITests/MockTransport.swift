import Foundation
import Testing
@testable import OneclickAI

/// A private URLSession and a unique .invalid host isolate concurrent tests.
/// Every URL, including unexpected URLs, is intercepted before DNS or the network.
final class MockTransport: @unchecked Sendable {
    struct Reply: Sendable {
        let status: Int
        let body: String
        let holdOpen: Bool
        let headers: [String: String]
        let chunkSize: Int
        init(_ status: Int = 200, _ body: String, holdOpen: Bool = false,
             headers: [String: String] = [:], chunkSize: Int = 11) {
            self.status = status
            self.body = body
            self.holdOpen = holdOpen
            self.headers = headers
            self.chunkSize = chunkSize
        }
    }

    struct Call: Sendable {
        let request: URLRequest
        let body: Data
        var json: [String: Any]? { try? JSONSerialization.jsonObject(with: body) as? [String: Any] }
    }

    private final class Traffic: @unchecked Sendable {
        private let lock = NSLock()
        private var queue: [String: [Reply]] = [:]
        private var calls: [String: [Call]] = [:]

        func register(_ replies: [Reply], host: String) { lock.withLock { queue[host] = replies } }
        func unregister(_ host: String) { lock.withLock { queue[host] = nil; calls[host] = nil } }
        func captured(_ host: String) -> [Call] { lock.withLock { calls[host] ?? [] } }

        func capture(_ request: URLRequest) -> Reply? {
            guard let host = request.url?.host else { return nil }
            var body = request.httpBody ?? Data()
            if body.isEmpty, let stream = request.httpBodyStream {
                stream.open()
                defer { stream.close() }
                var buffer = [UInt8](repeating: 0, count: 4096)
                while true {
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    if count <= 0 { break }
                    body.append(contentsOf: buffer.prefix(count))
                }
            }
            let call = Call(request: request, body: body)
            return lock.withLock {
                calls[host, default: []].append(call)
                guard let next = queue[host]?.first else { return nil }
                queue[host]?.removeFirst()
                return next
            }
        }
    }

    private final class Interceptor: URLProtocol, @unchecked Sendable {
        static let traffic = Traffic()
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}

        override func startLoading() {
            guard let url = request.url, let reply = Self.traffic.capture(request) else {
                client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
                return
            }
            let mime = reply.body.hasPrefix("data:") ? "text/event-stream" : "application/json"
            var headers = reply.headers
            headers["Content-Type"] = headers["Content-Type"] ?? mime
            let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: "HTTP/1.1",
                                           headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            // Deliberately split the wire format across arbitrary UTF-8 boundaries.
            let bytes = Data(reply.body.utf8)
            for start in stride(from: 0, to: bytes.count, by: reply.chunkSize) {
                client?.urlProtocol(self, didLoad: bytes.subdata(in: start..<min(start + reply.chunkSize, bytes.count)))
            }
            if !reply.holdOpen { client?.urlProtocolDidFinishLoading(self) }
        }
    }

    private let host = UUID().uuidString.lowercased() + ".invalid"
    let session: URLSession
    var endpoint: String { "https://\(host)/v1" }
    var calls: [Call] { Interceptor.traffic.captured(host) }

    init(_ replies: [Reply], delegateQueue: OperationQueue? = nil) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Interceptor.self]
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        // A loaded CI host can spend seconds scheduling URLProtocol and its
        // delegate. These bounds apply only to the intercepted test session.
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        session = URLSession(configuration: configuration, delegate: EndpointDelegate(), delegateQueue: delegateQueue)
        Interceptor.traffic.register(replies, host: host)
    }

    deinit {
        session.invalidateAndCancel()
        Interceptor.traffic.unregister(host)
    }

    func provider(stream: Bool = true, schema: Bool = false) -> AIServiceConfig {
        var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
        provider.baseURL = endpoint
        provider.isEnabled = true
        provider.streamResponses = stream
        provider.supportsStructuredOutput = schema
        return provider
    }
}
