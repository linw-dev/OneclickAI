import AppKit
import Testing
@testable import OneclickAI

@Test func samplePathsMatchTheLiveProjectorAndNeverIncludeValues() async throws {
    let data = #"[{"choices":[{"message":{"content":"private text"}}],"error":null,"标题":"title","normal key":false}]"#
    let paths = await WorkflowSampleFields.paths(in: data)
    #expect(paths == ["[0]", "[0].choices", "[0].choices[0]", "[0].choices[0].message",
                      "[0].choices[0].message.content", "[0].error", "[0].normal key", "[0].标题"])
    let root = try JSONSerialization.jsonObject(with: Data(data.utf8))
    for path in paths {
        #expect(try ResponseProjector.value(at: path, in: root) != nil)
    }
}

@Test func samplePathsOmitUnrepresentableKeysAndBoundLongDocuments() async throws {
    let mixed = #"{"a.b":1," [0]":2,"key[0]":3,"trailing ":4," leading":5,"x\ny":6,"":7,"ok":8}"#
    #expect(await WorkflowSampleFields.paths(in: mixed) == ["ok"])
    let array = String(repeating: "[", count: 48) + "0" + String(repeating: "]", count: 48)
    #expect(await WorkflowSampleFields.paths(in: array).count == 12)
    let many = try JSONSerialization.data(withJSONObject: Dictionary(uniqueKeysWithValues: (0..<100).map { ("k\($0)", $0) }))
    let paths = await WorkflowSampleFields.paths(in: String(decoding: many, as: UTF8.self))
    #expect(paths.count == WorkflowSampleFields.pathLimit)
    #expect(await WorkflowSampleFields.paths(in: "[0,1,2,3]") == ["[0]", "[1]", "[2]"])
    for invalid in ["", "{", "null", "true", "{\"key\":1}" + String(repeating: " ", count: WorkflowSampleFields.inputLimit)] {
        #expect(await WorkflowSampleFields.paths(in: invalid).isEmpty)
    }
}

@Test func samplePathsNeverMergeDelimitersWithAdjacentUnicode() async throws {
    // A leading accent can combine with a separator. A literal dot followed
    // by the same accent must not become a second, identical picker entry.
    let source = #"{"data":{"\u0301标签":"nested","普通":"ok"},"data.\u0301标签":"literal","rows":[{"\u093e":"vowel","e\u0301":"cafe\u0301"}],"x[\ufe0f":"bracket","y]\ufe0f":0,"z\u0d4e":[1]}"#
    let paths = await WorkflowSampleFields.paths(in: source)
    let expected = ["data", "data.普通", "rows", "rows[0]", "rows[0].e\u{301}", "z\u{d4e}"]
    #expect(paths.map { Data($0.utf8) } == expected.map { Data($0.utf8) })
    let root = try JSONSerialization.jsonObject(with: Data(source.utf8))
    for path in paths {
        #expect(try ResponseProjector.value(at: path, in: root) != nil)
    }
}

@Test func samplePathsSkipIndistinguishableSiblingsButKeepExactNestedKeys() async throws {
    let source = #"[{"é":"one","e\u0301":"two","\"标题\"":{"x":[null,["可用"]]}},{"e\u0301":"Café"}]"#
    let paths = await WorkflowSampleFields.paths(in: source)
    let expected = ["[0]", #"[0]."标题""#, #"[0]."标题".x"#, #"[0]."标题".x[0]"#,
                    #"[0]."标题".x[1]"#, #"[0]."标题".x[1][0]"#, "[1]", "[1].e\u{301}"]
    #expect(paths.map { Data($0.utf8) } == expected.map { Data($0.utf8) })
    let root = try JSONSerialization.jsonObject(with: Data(source.utf8))
    #expect(try ResponseProjector.value(at: #"[0]."标题".x[0]"#, in: root) is NSNull)
    #expect(try ResponseProjector.value(at: #"[0]."标题".x[1][0]"#, in: root) as? String == "可用")
    #expect(try ResponseProjector.value(at: "[1].é", in: root) as? String == "Café")
}

@MainActor
@Test func temporaryExampleAlwaysStaysOfflineAndExcludesFixtureContent() async throws {
    let credentials = MemoryCredentials()
    let mock = MockTransport([])
    var draft = WorkflowExample.template
    #expect(draft.endpointURL.isEmpty && draft.customHeaders.isEmpty)
    // Even an accidental mode change and a valid URL cannot activate a live request.
    draft.endpointURL = mock.endpoint
    let tester = WorkflowTestModel(offlineOnly: true)
    tester.input = WorkflowExample.input
    tester.sample = WorkflowExample.json
    tester.mode = .live
    tester.start(CustomWorkflowService(workflow: draft, session: mock.session, vault: CredentialVault(backend: credentials)))
    try await waitForAppState { !tester.isRunning }
    let result = try #require(tester.response)
    #expect(!tester.failed && !tester.isRunning)
    #expect(result.displayText != result.applyText && !result.applyText.isEmpty && result.errorText == nil)
    #expect(mock.calls.isEmpty && credentials.accessCount == 0)
    let saved = String(decoding: try JSONEncoder().encode(draft), as: UTF8.self)
    #expect(!saved.contains(tester.input) && !saved.contains(result.applyText))
}

@MainActor
@Test func workflowTokenInsertionUsesTheCaretAndNativeUndo() throws {
    let editor = NativeTextPane.Editor()
    let coordinator = NativeTextPane.Coordinator()
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    view.delegate = coordinator
    editor.view = view
    var draft = CustomWorkflow.defaultBodyTemplate
    let original = draft
    NativeTextPane(text: draft, monospaced: true, editor: editor) { draft = $0 }
        .apply(to: scroll, coordinator: coordinator)
    let token = "{{selection.processed.text}}"
    // Model two separate menu actions. In the app the main run loop closes
    // the undo group at the end of each event.
    coordinator.undo.groupsByEvent = false
    func insert(_ token: String) -> Bool {
        coordinator.undo.beginUndoGrouping()
        defer { coordinator.undo.endUndoGrouping() }
        return editor.insert(token, in: draft) { RequestTemplateRenderer.insertionRange(in: draft, selection: $0) }
    }
    #expect(insert(token))
    #expect(draft == original.replacingOccurrences(of: "{{selection.rawText}}", with: token))
    #expect(coordinator.undo.canUndo)
    let location = (draft as NSString).range(of: token).location
    editor.focus(selecting: NSRange(location: location + 6, length: 0))
    #expect(insert("{{workflow.name}}"))
    #expect(!draft.contains(token))
    #expect(draft.contains("{{workflow.name}}"))
    coordinator.undo.undo()
    #expect(draft.contains(token))
    let body = try RequestTemplateRenderer.render(template: draft, context: ["selection": ["processed": ["text": "茶 🌱"]]], mode: .json)
    #expect(body.text == #"{"text":"茶 🌱"}"#)
}

@Test func workflowTemplateSelectionRespectsUnicodeAndExactRange() {
    let source = "👩🏽‍💻 茶 {{selection.rawText}}"
    let tea = (source as NSString).range(of: "茶")
    let end = NSRange(location: source.utf16.count, length: 0)
    #expect(RequestTemplateRenderer.insertionRange(in: source, selection: tea) == tea)
    #expect(RequestTemplateRenderer.insertionRange(in: source, selection: end) == end)
    for range in [NSRange(location: NSNotFound, length: 0), NSRange(location: 1, length: 0),
                  NSRange(location: 2, length: 0), NSRange(location: 0, length: 3),
                  NSRange(location: 0, length: Int.max), NSRange(location: 55, length: 0)] {
        #expect(RequestTemplateRenderer.insertionRange(in: source, selection: range) == nil)
    }
}
