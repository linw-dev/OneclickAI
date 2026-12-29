import Testing
@testable import OneclickAI

@Test func settingsExampleShowsTheAppsDefaultActionAndKeepsCopyLocal() {
    let preview = SettingsPreviewExample(agentID: AIAgent.translateID, mode: .showFloatingPanel)
    #expect(preview.input != preview.output)
    #expect(preview.document(after: nil) == preview.input)
    #expect(preview.document(after: .copy) == preview.input)
    #expect(preview.actions == [.copy, .append, .replace])

    let replace = SettingsPreviewExample(agentID: AIAgent.codeExplainID, mode: .replaceSelection)
    #expect(replace.document(after: nil) == replace.output)
    #expect(replace.document(after: .copy) == replace.output)
    #expect(replace.document(after: .append) == replace.input + "\n" + replace.output)

    let append = SettingsPreviewExample(agentID: nil, mode: .appendAfterSelection)
    #expect(append.document(after: nil) == append.input + "\n" + append.output)
    #expect(append.document(after: .replace) == append.output)
    #expect(append.actions == [.copy, .replace, .append])
}
