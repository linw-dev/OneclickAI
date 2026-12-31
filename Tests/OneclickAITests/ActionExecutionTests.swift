import AppKit
import Testing
@testable import OneclickAI

@Test func actionDefaultsPreserveEarlierRulesAndSurviveSave() throws {
    let original = AIAgent.defaults[1]
    let blank = CustomWorkflow(name: "Ticket")
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    let before = try decoder.decode(AIAgent.self, from: encoder.encode(original))
    #expect(before.outputMode == nil && blank.outputMode == nil)
    for fallback in AIResultHandlingMode.allCases {
        #expect(fallback.overridden(by: before.outputMode) == fallback)
        for override in AIResultHandlingMode.allCases {
            var agent = before, workflow = blank
            agent.outputMode = override
            workflow.outputMode = override
            let ai = try decoder.decode(AIAgent.self, from: encoder.encode(agent))
            let http = try decoder.decode(CustomWorkflow.self, from: encoder.encode(workflow))
            #expect(fallback.overridden(by: ai.outputMode) == override)
            #expect(fallback.overridden(by: http.outputMode) == override)
            #expect(StatusCommand.agent(ai).outputMode == override)
        }
    }
    for invalid in ["null", #""unsupported""#] {
        let data = Data("{\"outputMode\":\(invalid)}".utf8)
        #expect(throws: DecodingError.self) { try decoder.decode(CustomWorkflow.self, from: data) }
    }
}

@MainActor
@Test func httpDefaultPreservesIdentifierAndTwoIndependentProjections() async throws {
    let mock = MockTransport([.init(200, #"{"data":{"title":"Resolved","url":"https://issues.example.com/DEV-2048"}}"#)])
    let action = CustomWorkflow(name: "Ticket", endpointURL: mock.endpoint,
                                responseDisplayPath: "data.title", responseApplyPath: "data.url")
    let input = sampleSelection(raw: "DEV-2048", full: "private")
    #expect(input.processed.text == "DEV 2048")
    let service = CustomWorkflowService(workflow: action, session: mock.session, vault: CredentialVault(backend: MemoryCredentials()))
    let result = try await service.execute(selection: input)
    #expect(mock.calls.count == 1)
    #expect(mock.calls.first?.json as? [String: String] == ["text": "DEV-2048"])
    #expect(result.displayText == "Resolved" && result.applyText == "https://issues.example.com/DEV-2048")
    let appended = TextReplacementService.append(result.applyText, to: input.rawText)
    #expect(appended == "DEV-2048\nhttps://issues.example.com/DEV-2048")
    let legacy = try JSONDecoder().decode(CustomWorkflow.self, from: Data("{}".utf8))
    let body = try CustomWorkflowService(workflow: legacy).renderRequestBody(selection: input)
    #expect(body.contains("DEV 2048"))
}

@MainActor
@Test func manualInputCannotEditAnotherAppOrBorrowItsIdentity() async throws {
    #expect(throws: SelectionPlan.Failure.self) { try SelectionSnapshot.manual(" \n ") }
    let sample = try SelectionSnapshot.manual("  line\n  value  ")
    #expect(sample.isManualInput && sample.rawText == "  line\n  value  ")
    #expect(sample.fullText == sample.rawText && sample.focusedElement == nil && sample.selectedRange == nil)
    #expect(sample.application.processIdentifier == ProcessInfo.processInfo.processIdentifier)
    for mode in AIResultHandlingMode.allCases {
        let outcome = await TextReplacementService.shared.applyResult("text", mode: mode, snapshot: sample, manual: true)
        #expect(outcome == .notSent)
    }
}

@Test func paletteChecksTheDisplayedRecipientBeforeRunning() throws {
    var workflow = CustomWorkflow(name: "Ticket", endpointURL: "https://api.example.com/private?token=hidden")
    let original = SelectionPlan(action: .workflow(workflow, .replaceSelection), autoSelection: .currentLine)
    #expect(original.destination == "POST api.example.com")
    #expect(try original.prepared(expected: original, manual: false, instruction: nil) == original)
    let fallback = try original.prepared(expected: original, manual: true, instruction: nil)
    #expect(fallback.autoSelection == .disabled && fallback.output == .showFloatingPanel)
    #expect(throws: SelectionPlan.Failure.self) {
        try original.prepared(expected: original, manual: true, instruction: "Not an AI action")
    }
    workflow.endpointURL = "https://different.example.com"
    let changed = SelectionPlan(action: .workflow(workflow, .replaceSelection), autoSelection: .currentLine)
    #expect(throws: SelectionPlan.Failure.self) {
        try changed.prepared(expected: original, manual: true, instruction: nil)
    }
}

@Test func temporaryAIInstructionDoesNotPersistOrEnableExtraRecipients() throws {
    let agent = AIAgent.defaults[0]
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    service.isEnabled = true
    let config = ProviderQuery.Configuration(agent: agent, services: [service], mode: .appendAfterSelection,
                                             compare: true, maximumConcurrent: 4)
    let plan = SelectionPlan(action: .agent(config), autoSelection: .disabled)
    let run = try plan.prepared(expected: plan, manual: false, instruction: "Temporary")
    guard case .agent(let edited) = run.action else { Issue.record("Wrong target"); return }
    #expect(edited.mode == .showFloatingPanel && edited.agent.systemPrompt == "Temporary")
    #expect(edited.eligible == config.eligible && edited.concurrent == 1)
    #expect(config.agent.systemPrompt == agent.systemPrompt && agent.systemPrompt != "Temporary")
}

@MainActor
@Test func actionAutoCopyDoesNotOverwriteNewClipboardContents() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let clipboard = PasteboardManager(pasteboard: board)
    let before = clipboard.changeCount
    try #require(clipboard.copy("copied during request"))
    #expect(clipboard.copyResult("old", ifUnchanged: before) == .notSent)
    #expect(clipboard.copyResult("old", ifUnchanged: nil) == .notSent)
    #expect(clipboard.copyResult("   ", ifUnchanged: clipboard.changeCount) == .notSent)
    #expect(board.string(forType: .string) == "copied during request")
    #expect(clipboard.copyResult("new", ifUnchanged: clipboard.changeCount) == .confirmed)
    #expect(board.string(forType: .string) == "new")
}
