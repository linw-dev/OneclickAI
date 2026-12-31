import Foundation
import Testing
@testable import OneclickAI

@Test @MainActor func wizardProjectsFieldsOfflineAndPersistsOnlyConfiguration() async throws {
    var draft = HTTPActionDraft()
    #expect(draft.configured == nil)
    let starter = try await draft.mapping.preview()
    let body = try #require(JSONSerialization.jsonObject(with: Data(starter.requestBodyText.utf8)) as? [String: String])
    #expect(body == ["text": "DEV-2048"])
    #expect(starter.applyText == "https://issues.example.com/DEV-2048")
    #expect(starter.displayText != starter.applyText)

    draft.name = "  Ticket  "
    draft.address = " https://service.example.invalid/lookup "
    draft.mapping.sample = #"{"rows":[{"summary":"Private test value","result":"Only for preview"}]}"#
    draft.mapping.display = "rows[0].summary"
    draft.mapping.write = "rows[0].result"
    let result = try await draft.mapping.preview()
    #expect(result.displayText == "Private test value")
    #expect(result.applyText == "Only for preview")
    let saved = try #require(draft.configured)
    #expect(saved.name == "Ticket")
    #expect(saved.endpointURL == "https://service.example.invalid/lookup")
    #expect(saved.httpMethod == .post && saved.requestBodyMode == .json)
    #expect(saved.responseDisplayPath == draft.mapping.display)
    #expect(saved.responseApplyPath == draft.mapping.write)
    #expect(!saved.requiresFullText && saved.customHeaders.isEmpty)
    let json = String(decoding: try JSONEncoder().encode(saved), as: UTF8.self)
    #expect(!json.contains("Private test value"))
    #expect(!json.contains("Only for preview"))
    #expect(!json.contains("DEV-2048"))
}

@Test @MainActor func wizardUsesExactFieldPathsAndRejectsInvalidProjection() async throws {
    var mapping = HTTPActionDraft.Mapping()
    mapping.display = "é"
    mapping.write = ""
    mapping.sample = #"{"é":"first","e\u0301":"second"}"#
    let original = mapping
    let first = try await mapping.preview()
    #expect(first.displayText == "first" && first.applyText == "first")
    mapping.display = "e\u{301}"
    #expect(mapping != original)
    let second = try await mapping.preview()
    #expect(second.displayText == "second" && second.applyText == "second")
    mapping.write = "missing"
    await #expect(throws: AIServiceError.self) { _ = try await mapping.preview() }
    mapping.sample = #"{"é":"ok","missing":"  "}"#
    await #expect(throws: AIServiceError.self) { _ = try await mapping.preview() }
}

@Test func wizardRequiresAnHTTPDestinationAndANonemptyName() {
    var draft = HTTPActionDraft()
    draft.name = "Ticket"
    for invalid in ["", "bad-url", "file:///tmp/sample", "https://name:pass@service.invalid"] {
        draft.address = invalid
        #expect(draft.configured == nil)
    }
    draft.address = "http://127.0.0.1:8080/test"
    #expect(draft.configured != nil)
    draft.name = "  \n "
    #expect(draft.configured == nil)
}
