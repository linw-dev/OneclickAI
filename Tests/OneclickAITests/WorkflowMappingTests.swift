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

@Test func workflowJSONReplayPreservesQuotesEscapesAndNumberSpelling() throws {
    let documents = [
        #""Friday \"review\" 🌱\n""#,
        #"  { "score":1.2300e+2, "label":"Caf\u00e9", "path":"a\/b" }  "#,
        #"["ASCII"]"#,
    ]
    for source in documents {
        for encoding in [String.Encoding.utf8, .utf16, .utf16BigEndian, .utf16LittleEndian,
                         .utf32BigEndian, .utf32LittleEndian] {
            let bytes = try #require(source.data(using: encoding))
            let parsed = try WorkflowResponsePayload.parseJSON(from: bytes)
            #expect(parsed.rawText.utf8.elementsEqual(source.utf8))
        }
    }
}

@MainActor
@Test func workflowPlainTextReplayKeepsLiteralQuotesAndWhitespace() async throws {
    let text = "  \"Friday 🌱\"\\n\r\n"
    let mock = MockTransport([.init(200, text)])
    let workflow = CustomWorkflow(name: "Literal", endpointURL: mock.endpoint, requestBodyMode: .rawText,
                                  responseBodyMode: .plainText, requestBodyTemplate: "{{selection.rawText}}")
    let service = CustomWorkflowService(workflow: workflow, session: mock.session,
                                        vault: CredentialVault(backend: MemoryCredentials()))
    let input = sampleSelection(raw: text)
    let live = try await service.preview(selection: input)
    let replay = try await service.simulate(selection: input, response: live.rawResponseText)
    #expect(mock.calls.count == 1 && mock.calls.first?.body == Data(text.utf8))
    for result in [live, replay] {
        try result.validateForExecution()
        #expect(result.requestBodyText.utf8.elementsEqual(text.utf8))
        #expect(result.rawResponseText.utf8.elementsEqual(text.utf8))
        #expect(result.applyText.utf8.elementsEqual(text.utf8))
    }
}
