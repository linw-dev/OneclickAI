import Foundation
import Testing
@testable import OneclickAI

@Test func actionTemplateAgentContainsOnlyNameAndPromptAndImportsDisconnected() throws {
    var source = AIAgent.defaults[0]
    source.systemPrompt = "Translate exactly.\nKeep identifier é and e\u{301} distinct."
    source.outputMode = .replaceSelection
    let provider = UUID()
    source.useOnly([provider], among: [provider])
    source.serviceBindings = [.init(serviceID: provider, parameterOverrides: [])]
    source.iconImagePNGData = Data("private icon".utf8)
    let data = try ActionTemplate(agent: source).encoded()
    let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(Set(json.keys) == ["version", "type", "name", "systemPrompt"])
    let loaded = try ActionTemplate.decode(data)
    #expect(loaded.makeWorkflow() == nil)
    let first = try #require(loaded.makeAgent())
    let second = try #require(loaded.makeAgent())
    #expect(first.id != source.id && first.id != second.id)
    #expect(first.systemPrompt.utf8.elementsEqual(source.systemPrompt.utf8))
    #expect(first.allowedServiceIDs == [])
    #expect(!first.isServiceIncluded(provider))
    #expect(!first.isServiceIncluded(UUID()))
    #expect(first.serviceBindings.isEmpty)
    #expect(first.outputMode == .showFloatingPanel)
    #expect(first.iconImagePNGData == nil)
}

@Test func actionTemplateWorkflowExcludesDestinationCredentialsAndAutomation() throws {
    var source = CustomWorkflow(name: "Private ticket", endpointURL: "https://secret.example.invalid/private?token=hidden",
                                httpMethod: .patch, requestBodyMode: .formURLEncoded, responseBodyMode: .plainText,
                                responseTextExtractionMode: .regex, allowsInsecureTLS: true,
                                customHeaders: [.init(name: "Authorization", value: "Bearer secret-header")],
                                requestBodyTemplate: "ticket={{selection.rawText}}",
                                responseDisplayPath: "(title)", responseApplyPath: "(link)", responseErrorPath: "(error)")
    source.outputMode = .appendAfterSelection
    let template = ActionTemplate(workflow: source)
    let data = try template.encoded()
    let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(Set(json.keys) == ["version", "type", "name", "method", "requestBodyMode", "requestBodyTemplate",
                               "responseBodyMode", "responseTextExtractionMode", "responseDisplayPath",
                               "responseApplyPath", "responseErrorPath"])
    let text = String(decoding: data, as: UTF8.self)
    for value in ["secret", "hidden", "Authorization", source.id.uuidString] {
        #expect(!text.contains(value))
    }
    let loaded = try ActionTemplate.decode(data)
    #expect(loaded == template)
    #expect(loaded.makeAgent() == nil)
    let first = try #require(loaded.makeWorkflow())
    let second = try #require(loaded.makeWorkflow())
    #expect(first.id != source.id && first.id != second.id)
    #expect(first.endpointURL.isEmpty && first.customHeaders.isEmpty && !first.allowsInsecureTLS)
    #expect(first.selectionSetupIssue != nil)
    #expect(first.outputMode == .showFloatingPanel)
    #expect(ActionTemplate(workflow: first) == template)
}

@Test func actionTemplateRejectsUnexpectedFieldsVersionsTypesAndExcessSize() throws {
    let data = try ActionTemplate(agent: AIAgent.defaults[0]).encoded()
    let original = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    for key in ["id", "apiKey", "endpointURL", "customHeaders", "allowedServiceIDs", "serviceBindings",
                "keyboardShortcut", "outputMode", "allowsInsecureTLS", "requestBodyTemplate"] {
        var json = original
        json[key] = NSNull()
        let bytes = try JSONSerialization.data(withJSONObject: json)
        #expect(throws: ActionTemplate.Failure.self) { _ = try ActionTemplate.decode(bytes) }
    }
    for json in [
        #"{"type":"ai","version":2,"name":"x","systemPrompt":"a"}"#,
        #"{"type":"ai","version":1,"name":" ","systemPrompt":"a"}"#,
        #"{"type":"http","version":1,"name":"x","systemPrompt":"a"}"#,
        #"{"type":"shell","version":1,"name":"x","systemPrompt":"a"}"#,
        #"{"type":"ai","version":1,"name":"x","systemPrompt":false}"#,
        #"[]"#
    ] {
        #expect(throws: ActionTemplate.Failure.self) { _ = try ActionTemplate.decode(Data(json.utf8)) }
    }
    var large = AIAgent.defaults[0]
    large.systemPrompt = String(repeating: "a", count: ActionTemplate.byteLimit + 1)
    #expect(throws: ActionTemplate.Failure.self) { _ = try ActionTemplate(agent: large).encoded() }
    #expect(throws: ActionTemplate.Failure.self) { _ = try ActionTemplate.decode(Data(large.systemPrompt.utf8)) }
}

@Test func actionTemplateReadsABoundedLocalFile() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
    defer { try? FileManager.default.removeItem(at: url) }
    let template = ActionTemplate(workflow: WorkflowExample.template)
    try template.encoded().write(to: url, options: .atomic)
    let read = try ActionTemplate.read(url)
    #expect(read == template)
    try Data(repeating: 0x20, count: ActionTemplate.byteLimit + 1).write(to: url, options: .atomic)
    #expect(throws: ActionTemplate.Failure.self) { _ = try ActionTemplate.read(url) }
}
