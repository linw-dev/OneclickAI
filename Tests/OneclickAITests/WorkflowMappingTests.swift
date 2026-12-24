import Foundation
import Testing
@testable import OneclickAI

@MainActor
@Test func workflowEmptyMarkupNeverBecomesWritebackContent() async throws {
    let sample = #"<html><body><h1>Ready</h1><p class="output">   </p></body></html>"#
    for mode in [CustomWorkflowTextExtractionMode.cssSelector, .xpath] {
        let mock = MockTransport([.init(200, sample)])
        let workflow = CustomWorkflow(name: "Empty", endpointURL: mock.endpoint, responseBodyMode: .plainText,
                                      responseTextExtractionMode: mode,
                                      responseDisplayPath: mode == .cssSelector ? "h1" : "//h1",
                                      responseApplyPath: mode == .cssSelector ? ".output" : "//p")
        let service = CustomWorkflowService(workflow: workflow, session: mock.session,
                                            vault: CredentialVault(backend: MemoryCredentials()))
        let model = WorkflowTestModel()
        model.sample = sample
        model.start(service)
        try await waitForAppState { !model.isRunning }
        #expect(model.failed)
        #expect(mock.calls.isEmpty)
        await #expect(throws: AIServiceError.self) {
            _ = try await service.execute(selection: sampleSelection(raw: "Original"))
        }
    }
}

@MainActor
@Test func workflowIgnoresBlankNodesWhenJoiningTextAndCheckingErrors() async throws {
    let sample = #"<html><body><p>First</p><p></p><p>Second</p><div class="error">   </div></body></html>"#
    let mock = MockTransport([.init(200, sample)])
    let workflow = CustomWorkflow(name: "Text", endpointURL: mock.endpoint, responseBodyMode: .plainText,
                                  responseTextExtractionMode: .cssSelector, responseDisplayPath: "p",
                                  responseErrorPath: ".error")
    let service = CustomWorkflowService(workflow: workflow, session: mock.session,
                                        vault: CredentialVault(backend: MemoryCredentials()))
    let result = try await service.execute(selection: sampleSelection(raw: "Original"))
    #expect(result.displayText == "First\nSecond" && result.applyText == result.displayText)
}

@MainActor
@Test func workflowMixedChildAndDescendantSelectorsCheckNestedErrors() async throws {
    let sample = #"<html><body><div><blockquote><p><b>Draft</b><span class="error">Blocked</span></p></blockquote></div></body></html>"#
    let mock = MockTransport([.init(200, sample)])
    let workflow = CustomWorkflow(name: "Review", endpointURL: mock.endpoint, responseBodyMode: .plainText,
                                  responseTextExtractionMode: .cssSelector, responseDisplayPath: "b",
                                  responseErrorPath: "div > blockquote .error")
    let service = CustomWorkflowService(workflow: workflow, session: mock.session,
                                        vault: CredentialVault(backend: MemoryCredentials()))
    let selection = sampleSelection(raw: "Original")
    let preview = try await service.simulate(selection: selection, response: sample)
    #expect(preview.errorText == "Blocked")
    #expect(throws: AIServiceError.self) { try preview.validateForExecution() }
    await #expect(throws: AIServiceError.self) { _ = try await service.execute(selection: selection) }
}

@Test func workflowChildSelectorRequiresBothSides() {
    for selector in ["> p", "div >", "div > > p"] {
        #expect(throws: AIServiceError.self) { try CSSSelectorTranslator.translateToXPath(selector) }
    }
}
