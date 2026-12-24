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
@Test func workflowReplayKeepsDistinctUnicodeKeysAndTheirParent() async throws {
    let source = #"{"rows":[{"é":"display","e\u0301":"write","error":null}]}"#
    let mock = MockTransport([.init(200, source)])
    let workflow = CustomWorkflow(name: "Review", endpointURL: mock.endpoint, responseDisplayPath: "rows[0].é",
                                  responseApplyPath: "rows[0].e\u{301}", responseErrorPath: "rows[0].error")
    let service = CustomWorkflowService(workflow: workflow, session: mock.session,
                                        vault: CredentialVault(backend: MemoryCredentials()))
    let input = sampleSelection(raw: "Draft")
    let live = try await service.execute(selection: input)
    let replay = try await service.simulate(selection: input, response: live.rawText)
    try replay.validateForExecution()
    #expect(live.displayText == "display" && live.applyText == "write")
    #expect(replay.displayText == live.displayText && replay.applyText == live.applyText)
    #expect(replay.errorText == nil && replay.rawResponseText.utf8.elementsEqual(source.utf8))
    #expect(mock.calls.count == 1)

    let root = try JSONSerialization.jsonObject(with: Data(source.utf8))
    let parent = try #require(try ResponseProjector.value(at: "rows[0]", in: root))
    for pretty in [true, false] {
        let text = try ResponseProjector.stringify(parent, prettyPrinted: pretty)
        let decoded = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? NSDictionary)
        #expect(decoded.count == 3)
        #expect(decoded.object(forKey: "é") as? String == "display")
        #expect(decoded.object(forKey: "e\u{301}") as? String == "write")
    }
}

@Test func workflowErrorPathDoesNotGuessBetweenEquivalentKeys() throws {
    let source = #"{"Å":"blocked","A\u030a":false}"#
    let payload = try WorkflowResponsePayload.parseJSON(from: Data(source.utf8))
    // The Angstrom sign is canonically equal to both keys, but neither is
    // an exact match. Treating a random sibling as false could allow a write.
    #expect(throws: AIServiceError.self) {
        _ = try payload.extractOptionalString(path: "\u{212B}", extractionMode: .fullText, prettyPrintedObjects: false)
    }
}

@Test func workflowEditsNoticeChangesToTheExactSpellingOfExpressions() throws {
    for field in [\CustomWorkflow.responseDisplayPath, \.responseApplyPath, \.responseErrorPath, \.requestBodyTemplate] {
        var before = CustomWorkflow(name: "Draft")
        before[keyPath: field] = "rows[0].é"
        var edited = before
        edited[keyPath: field] = "rows[0].e\u{301}"
        // The settings store and the preview both compare whole workflows.
        #expect(before != edited)
        let bytes = try JSONEncoder().encode(edited)
        let saved = try JSONDecoder().decode(CustomWorkflow.self, from: bytes)
        #expect(saved == edited && saved[keyPath: field].utf8.elementsEqual(edited[keyPath: field].utf8))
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
