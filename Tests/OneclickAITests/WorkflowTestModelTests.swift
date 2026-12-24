import Foundation
import Testing
@testable import OneclickAI

@MainActor
@Test func offlineWorkflowTestNeedsNoEndpointAndPreservesExactInput() async throws {
    let mock = MockTransport([])
    let credentials = MemoryCredentials()
    var header = CustomWorkflowHeader(name: "X-Test")
    header.credential = CredentialReference(endpoint: mock.endpoint)
    let workflow = CustomWorkflow(name: "Offline", httpMethod: .delete, customHeaders: [header],
        requestBodyTemplate: #"{"text":{{selection.rawText}},"app":{{application.bundleIdentifier}},"all":{{selection.fullText}}}"#,
        responseDisplayPath: "title", responseApplyPath: "data[0]", responseErrorPath: "error")
    let service = CustomWorkflowService(workflow: workflow, session: mock.session, vault: CredentialVault(backend: credentials))
    let model = WorkflowTestModel()
    #expect(model.mode == .offline)
    model.input = "  Leading \"space\" and 🍵\n"
    model.start(service)
    try await waitForAppState { !model.isRunning }
    let body = try #require(model.requestBody)
    let decoded = try #require(JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: String])
    #expect(decoded == ["app": "test.example.editor", "text": model.input, "all": model.input])
    #expect(!model.failed && model.response == nil)
    model.sample = #"{"title":"Review","data":["  Text\n"],"error":false}"#
    #expect(model.requestBody == nil && model.status == nil)
    model.start(service)
    try await waitForAppState { !model.isRunning }
    #expect(!model.failed && model.response?.displayText == "Review")
    #expect(model.response?.applyText == "  Text\n")
    #expect(credentials.accessCount == 0 && mock.calls.isEmpty)
}

@MainActor
@Test func editingOfflineSampleInvalidatesThePreviousMappingEvenForEquivalentUnicode() async throws {
    let mock = MockTransport([])
    let workflow = CustomWorkflow(name: "Draft", responseDisplayPath: "text")
    let service = CustomWorkflowService(workflow: workflow, session: mock.session,
                                        vault: CredentialVault(backend: MemoryCredentials()))
    let model = WorkflowTestModel()
    model.sample = #"{"text":"Café"}"#
    model.start(service)
    try await waitForAppState { !model.isRunning }
    let first = try #require(model.response)
    let revision = model.sampleRevision
    model.sample = "{\"text\":\"Cafe\u{301}\"}"
    #expect(model.sampleRevision > revision)
    #expect(model.status == nil && model.requestBody == nil && model.rawResponse == nil && model.response == nil)
    model.start(service)
    try await waitForAppState { !model.isRunning }
    let second = try #require(model.response)
    #expect(!first.displayText.utf8.elementsEqual(second.displayText.utf8))
    #expect(second.applyText.utf8.elementsEqual("Cafe\u{301}".utf8))
    #expect(mock.calls.isEmpty)
}

@MainActor
@Test func simulationReportsFailuresAndUsesTheSameWritebackRules() async throws {
    let mock = MockTransport([])
    var workflow = CustomWorkflow(name: "Demo", responseDisplayPath: "text", responseErrorPath: "error")
    let model = WorkflowTestModel()
    for sample in [#"{"text":"ok","error":"private-message"}"#, #"{"text":" "}"#, "{}", "{"] {
        model.sample = sample
        model.start(CustomWorkflowService(workflow: workflow, session: mock.session))
        try await waitForAppState { !model.isRunning }
        #expect(model.failed)
        #expect(model.status?.contains("private-message") == false)
    }
    workflow.httpMethod = .get
    let service = CustomWorkflowService(workflow: workflow, session: mock.session)
    await #expect(throws: AIServiceError.self) {
        _ = try await service.simulate(selection: sampleSelection(raw: "test"), response: #"{"text":"ok"}"#)
    }
    let oversized = String(repeating: "a", count: HTTPTransport.bodyLimit + 1)
    await #expect(throws: AIServiceError.self) {
        _ = try await service.simulate(selection: sampleSelection(raw: "test"), response: oversized)
    }
    #expect(mock.calls.isEmpty)
}

@MainActor
@Test func liveTestIsSingleShotAndResponseCanBeReplayedOffline() async throws {
    let mock = MockTransport([.init(200, #"{"a":"First","b":"Second"}"#)])
    var workflow = CustomWorkflow(name: "Test", endpointURL: mock.endpoint, responseDisplayPath: "a")
    let model = WorkflowTestModel()
    model.input = "demo"
    model.mode = .live
    let service = CustomWorkflowService(workflow: workflow, session: mock.session)
    model.start(service)
    model.start(service)
    try await waitForAppState { !model.isRunning }
    #expect(!model.failed && model.response?.displayText == "First")
    model.useResponseLocally()
    #expect(model.mode == .offline && model.sample.contains("Second") && model.response == nil)
    workflow.responseDisplayPath = "b"
    model.start(CustomWorkflowService(workflow: workflow, session: mock.session))
    try await waitForAppState { !model.isRunning }
    #expect(model.response?.applyText == "Second")
    #expect(mock.calls.count == 1)
}

@MainActor
@Test func editingDuringLiveTestCancelsAndClearsTheOldPreview() async throws {
    let mock = MockTransport([.init(200, "{", holdOpen: true)])
    let workflow = CustomWorkflow(name: "Test", endpointURL: mock.endpoint)
    let model = WorkflowTestModel()
    model.mode = .live
    model.start(CustomWorkflowService(workflow: workflow, session: mock.session))
    try await waitForAppState { !mock.calls.isEmpty }
    model.input = "New sample"
    try await Task.sleep(for: .milliseconds(30))
    #expect(!model.isRunning && model.response == nil && model.status == nil && model.requestBody == nil)
    #expect(mock.calls.count == 1)
}

@MainActor
@Test func unmappedSuccessCanBeReplayedButHTTPFailureBodiesStayHidden() async throws {
    let mock = MockTransport([.init(200, #"{"ok":"review"}"#), .init(403, "private-value")])
    var workflow = CustomWorkflow(name: "Test", endpointURL: mock.endpoint, responseDisplayPath: "missing")
    let model = WorkflowTestModel()
    model.mode = .live
    model.start(CustomWorkflowService(workflow: workflow, session: mock.session))
    try await waitForAppState { !model.isRunning }
    #expect(model.failed && model.rawResponse?.contains("review") == true)
    model.useResponseLocally()
    workflow.responseDisplayPath = "ok"
    model.start(CustomWorkflowService(workflow: workflow, session: mock.session))
    try await waitForAppState { !model.isRunning }
    #expect(!model.failed && model.response?.applyText == "review" && mock.calls.count == 1)
    model.mode = .live
    model.start(CustomWorkflowService(workflow: workflow, session: mock.session))
    try await waitForAppState { !model.isRunning }
    #expect(model.failed && model.rawResponse == nil && mock.calls.count == 2)
    #expect(model.status?.contains("private-value") == false)
}

@MainActor
@Test func invalidErrorPathsStopWritebackButMissingOptionalValuesAreFine() async throws {
    let selection = sampleSelection(raw: "Example")
    let mock = MockTransport([])
    let sample = #"[{"rows":[["ok"]]}]"#
    var workflow = CustomWorkflow(name: "Example", responseDisplayPath: "[0].rows[0][0]", responseErrorPath: "[0].error")
    let value = try await CustomWorkflowService(workflow: workflow, session: mock.session)
        .simulate(selection: selection, response: sample)
    #expect(value.applyText == "ok" && value.errorText == nil)
    for path in ["error[bad]", "error[-1]", "a..b", ".error", "a.", "[0]key", "error.[0]", "a[0", "a[+2]"] {
        workflow.responseErrorPath = path
        let client = CustomWorkflowService(workflow: workflow, session: mock.session)
        await #expect(throws: AIServiceError.self) {
            _ = try await client.simulate(selection: selection, response: sample)
        }
    }
    workflow.responseBodyMode = .plainText
    workflow.responseTextExtractionMode = .regex
    workflow.responseDisplayPath = "hello"
    workflow.responseErrorPath = "["
    let bad = CustomWorkflowService(workflow: workflow, session: mock.session)
    await #expect(throws: AIServiceError.self) {
        _ = try await bad.simulate(selection: selection, response: "hello")
    }
    workflow.responseErrorPath = "ERROR"
    let good = CustomWorkflowService(workflow: workflow, session: mock.session)
    let checked = try await good.simulate(selection: selection, response: "hello")
    #expect(checked.applyText == "hello" && checked.errorText == nil)
    #expect(mock.calls.isEmpty)
}

@MainActor
@Test func htmlMappingsShareOneResponseAndNeverReuseAnotherDocument() async throws {
    var workflow = CustomWorkflow(name: "Markup", responseBodyMode: .plainText,
                                  responseTextExtractionMode: .cssSelector,
                                  responseDisplayPath: "div > h1", responseApplyPath: "#text", responseErrorPath: ".issue")
    let mock = MockTransport([])
    let selection = sampleSelection(raw: "example")
    for index in 0..<4 {
        if index == 2 {
            workflow.responseTextExtractionMode = .xpath
            workflow.responseDisplayPath = "//div/h1/text()"
            workflow.responseApplyPath = "//p/text()"
            workflow.responseErrorPath = "//span/text()"
        }
        let service = CustomWorkflowService(workflow: workflow, session: mock.session)
        let source = #"<html><body><div><h1>Title \#(index)</h1><p id="text">Value \#(index)</p><span class="issue">false</span></div></body></html>"#
        let value = try await service.simulate(selection: selection, response: source)
        #expect(value.displayText == "Title \(index)" && value.applyText == "Value \(index)")
        #expect(value.errorText == "false")
        try value.validateForExecution()
    }
    #expect(mock.calls.isEmpty)
}
