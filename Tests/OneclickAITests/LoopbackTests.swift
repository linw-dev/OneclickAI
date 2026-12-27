import Foundation
import Testing
@testable import OneclickAI

/// Exercise URLSession and its delegate on a real socket. The harness can choose
/// a port, never the host, prompt, authorization, file or application settings.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_LOOPBACK_PORT"] != nil))
func loopbackTransport() async throws {
    let port = try #require(UInt16(ProcessInfo.processInfo.environment["ONECLICK_LOOPBACK_PORT"] ?? ""))
    try #require(port >= 1024)
    let address = "http://127.0.0.1:\(port)"
    let session = HTTPTransport.makeSession()
    defer { session.invalidateAndCancel() }
    let vault = CredentialVault(backend: MemoryCredentials())
    var config = AIServiceConfig.preset(kind: .openAI, priority: 0)
    config.baseURL = address + "/v1"
    config.model = "example"
    config.streamResponses = true
    config.supportsStructuredOutput = true
    config.apiKey = "fixture-only"
    let provider = OpenAICompatibleService(config: config, session: session, vault: vault)
    let agent = AIAgent(id: UUID(), name: "Example", systemPrompt: "Fixture", temperature: 0, maxTokens: 64)

    #expect(try await provider.availableModels() == ["example", "example-2"])
    var previews = [String]()
    let result = try await provider.streamTransform(text: "stream", agent: agent) { previews.append($0) }
    #expect(result.text == "中文 🍵\nNext")
    #expect(!previews.isEmpty && previews.allSatisfy { result.text.hasPrefix($0) })
    #expect(try await provider.transform(text: "retry", agent: agent).text == "ready")

    // A valid JSON envelope does not make text after a stop a completed reply.
    previews.removeAll()
    let padded = try await provider.streamTransform(text: "padded", agent: agent) { previews.append($0) }
    #expect(previews.first == "First")
    #expect(padded.text == "First 第二段")
    let stopped = tr("模型未正常结束文本输出，已停止自动写回。")
    for (input, expected) in [
        ("late", stopped), ("malformed", stopped), ("refused", tr("供应商拒绝了本次请求。"))
    ] {
        previews.removeAll()
        do {
            _ = try await provider.streamTransform(text: input, agent: agent) { previews.append($0) }
            Issue.record("An interrupted or refused reply must not be eligible for write-back")
        } catch let error as AIServiceError {
            #expect(error.localizedDescription == expected)
            #expect(previews == ["First"])
        }
    }

    for (input, status) in [("redirect", 307), ("denied", 403)] {
        do {
            _ = try await provider.transform(text: input, agent: agent)
            Issue.record("Should fail without redirecting or returning the error body")
        } catch let error as AIServiceError {
            #expect(error.localizedDescription.contains(String(status)))
            #expect(!error.localizedDescription.contains("fixture-only"))
        }
    }

    let workflow = CustomWorkflow(name: "Test", endpointURL: address + "/workflow",
                                  customHeaders: [CustomWorkflowHeader(name: "X-Test", value: "sample")],
                                  requestBodyTemplate: #"{"value":{{selection.rawText}}}"#,
                                  responseDisplayPath: "title", responseApplyPath: "value")
    let client = CustomWorkflowService(workflow: workflow, session: session, vault: vault)
    let selection = sampleSelection(raw: "Line \"1\"\n🍵", full: "never transmit")
    let projected = try await client.execute(selection: selection)
    #expect(projected.displayText == "Check")
    #expect(projected.applyText == "  Line \"1\"\n🍵\n")

    let invalid = CustomWorkflow(name: "UTF-8", endpointURL: address + "/invalid-text",
                                 httpMethod: .get, responseBodyMode: .plainText, requestBodyTemplate: "")
    let invalidClient = CustomWorkflowService(workflow: invalid, session: session, vault: vault)
    do {
        _ = try await invalidClient.execute(selection: selection)
        Issue.record("A malformed string must not be written back with replacement characters")
    } catch let error as AIServiceError {
        #expect(error.localizedDescription.contains("UTF-8"))
    }

    // The wire size fits the limit. The decoded body is much larger.
    let request = URLRequest(url: try #require(URL(string: address + "/gzip")))
    do {
        _ = try await HTTPTransport.readBody(for: request, in: session, limit: 16_384,
                                             validate: ProviderHTTPFailure.validate)
        Issue.record("Accepted oversized compressed data")
    } catch let error as AIServiceError {
        #expect(error.localizedDescription == HTTPTransport.responseTooLarge.localizedDescription)
    }

    // Cancel after the first valid preview while the server holds the connection open.
    var started = false
    let pending = Task {
        try await provider.streamTransform(text: "cancel", agent: agent) { _ in started = true }
    }
    defer { pending.cancel() }
    let deadline = ContinuousClock.now + .seconds(3)
    while !started && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    try #require(started)
    let start = ContinuousClock.now
    pending.cancel()
    do {
        _ = try await pending.value
        Issue.record("A cancelled stream must not complete")
    } catch {
        #expect(error is CancellationError || (error as? URLError)?.code == .cancelled)
    }
    #expect(start.duration(to: .now) < .seconds(2))
}
