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

@Test func rehearsalNeverPersistsFanOverridesOrEditsIntoAnotherRun() {
    var state = ApplicationRehearsal()
    state.select(.menu)
    state.run(agentID: AIAgent.summaryID, leading: true)
    #expect(state.pane == .result)
    #expect(state.temporaryAgentID == AIAgent.summaryID)
    #expect(state.leading)
    state.perform(.copy)
    #expect(state.copied)
    #expect(state.effect(default: .showFloatingPanel) == .showFloatingPanel)
    state.perform(.replace)
    #expect(!state.copied)
    #expect(state.effect(default: .showFloatingPanel) == .replaceSelection)
    state.select(.source)
    #expect(state.effect(default: .replaceSelection) == .showFloatingPanel)
    state.select(.result)
    #expect(state.temporaryAgentID == AIAgent.summaryID)
    state.undo()
    #expect(state.effect(default: .replaceSelection) == .showFloatingPanel)
    state.run()
    #expect(state == ApplicationRehearsal())
    #expect(state.effect(default: .appendAfterSelection) == .appendAfterSelection)
}

@Test func rehearsalUsesTheSelectedModeAndAgentUntilReset() {
    var state = ApplicationRehearsal()
    for mode in AIResultHandlingMode.allCases {
        state.run(agentID: AIAgent.polishID)
        #expect(state.effect(default: mode) == mode)
        state.perform(.append)
        #expect(state.effect(default: mode) == .appendAfterSelection)
        state.select(.menu)
        #expect(state.temporaryAgentID == nil)
        #expect(state.edit == nil)
    }
    let summary = SettingsPreviewExample(agentID: AIAgent.summaryID, mode: .showFloatingPanel)
    let polish = SettingsPreviewExample(agentID: AIAgent.polishID, mode: .showFloatingPanel)
    #expect(summary.output != polish.output)
    #expect(summary.input.count > summary.output.count)
}
