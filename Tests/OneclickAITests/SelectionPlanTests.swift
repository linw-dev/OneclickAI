import Foundation
import Testing
@testable import OneclickAI

private func service(_ address: String = "https://a.invalid/é") -> AIServiceConfig {
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    provider.baseURL = address
    provider.isEnabled = true
    return provider
}

private func plan(
    _ services: [AIServiceConfig], agent: AIAgent = AIAgent.defaults[0],
    mode: AIResultHandlingMode = .showFloatingPanel, compare: Bool = false
) -> SelectionPlan {
    let configuration = ProviderQuery.Configuration(
        agent: agent, services: services, mode: mode, compare: compare, maximumConcurrent: 2
    )
    return .init(action: .agent(configuration), autoSelection: .disabled)
}

@MainActor
@Test func incompleteSelectionTargetsNeverActivateAnEditorOrReadASelection() async {
    let valid = service()
    var excluded = AIAgent.defaults[0]
    excluded.excludedServiceIDs = [valid.id]
    var missingModel = valid
    missingModel.model = " \n"
    var moved = valid
    moved.credential = CredentialReference(endpoint: "https://b.invalid")
    var invalidHeader = valid
    invalidHeader.credential = CredentialReference(id: valid.id, endpoint: valid.baseURL)
    invalidHeader.apiKeyHeaderName = "X-\u{212A}ey"
    var header = CustomWorkflowHeader(name: "X-Test")
    var workflow = CustomWorkflow(name: "Test", endpointURL: "https://a.invalid/",
                                  customHeaders: [header], requestBodyTemplate: "{{selection.fullText}}")
    func workflowPlan(_ value: CustomWorkflow) -> SelectionPlan {
        .init(action: .workflow(value, .showFloatingPanel), autoSelection: .currentLine)
    }
    let noValue = workflowPlan(workflow)
    header.credential = moved.credential
    workflow.customHeaders = [header]
    let wrongOrigin = workflowPlan(workflow)
    workflow.customHeaders = []
    workflow.endpointURL = ""
    let empty = workflowPlan(workflow)
    workflow.endpointURL = "not a url?private=example"
    let cases: [(SelectionPlan, SettingsTab)] = [
        (plan([valid], agent: excluded), .agents), (plan([missingModel]), .services),
        (plan([moved]), .services), (plan([missingModel, moved]), .services), (plan([invalidHeader]), .services),
        (plan([service("https://a.invalid:0/?private=example")]), .services),
        (noValue, .workflows), (wrongOrigin, .workflows), (empty, .workflows), (workflowPlan(workflow), .workflows)
    ]
    for (candidate, tab) in cases {
        do {
            _ = try await SelectionPlan.capture(
                resolve: { candidate },
                activate: { Issue.record("Activated an editor without a usable target"); return true },
                read: { _, _ in Issue.record("Read from an editor without a usable target"); return nil }
            )
            Issue.record("Expected a setup error")
        } catch {
            #expect(error.settings == tab)
            #expect(!error.message.contains("private=example"))
            #expect(error.workflowID == (tab == .workflows ? workflow.id : nil))
        }
    }
}

@MainActor
@Test func interruptedSelectionCaptureNeverDeliversInput() async {
    let candidate = plan([service()])
    for stop in ["cancel", "activate", "read"] {
        let result = await Task { @MainActor in
            if stop == "cancel" { withUnsafeCurrentTask { $0?.cancel() } }
            return try? await SelectionPlan.capture(
                resolve: { candidate },
                activate: {
                    #expect(stop != "cancel")
                    return stop != "activate"
                },
                read: { _, _ in
                    #expect(stop == "read")
                    withUnsafeCurrentTask { $0?.cancel() }
                    return sampleSelection(raw: "fixture")
                }
            ).1.rawText
        }.value
        #expect(result == nil)
    }
}

@MainActor
@Test func settingsChangesDuringActivationOrCopyDiscardTheSelection() async {
    let a = service(), b = service("https://b.invalid")
    var otherPath = a
    otherPath.baseURL = "https://a.invalid/e\u{301}"
    #expect(a.baseURL == otherPath.baseURL && a != otherPath)
    let composed = "café", decomposed = "cafe\u{301}"
    var model = a
    model.model = composed
    var otherModel = model
    otherModel.model = decomposed
    var header = a
    header.credential = CredentialReference(id: a.id, endpoint: a.baseURL)
    header.apiKeyPrefix = composed
    var editedHeader = header
    editedHeader.apiKeyPrefix = decomposed
    var custom = a
    let parameter = AIModelParameterDefinition(key: composed, valueType: .string, stringValue: composed)
    custom.modelParameters = [parameter]
    var otherKey = custom, otherValue = custom
    otherKey.modelParameters[0].key = decomposed
    otherValue.modelParameters[0].stringValue = decomposed
    var agent = AIAgent.defaults[0]
    agent.systemPrompt = composed
    agent.serviceBindings = [.init(serviceID: custom.id, parameterOverrides: [.fromDefinition(parameter)])]
    var otherPrompt = agent, otherOverride = agent
    otherPrompt.systemPrompt = decomposed
    otherOverride.serviceBindings[0].parameterOverrides[0].stringValue = decomposed
    let original = plan([a, b])
    var workflow = CustomWorkflow(name: "Test", endpointURL: a.baseURL)
    let before = SelectionPlan(action: .workflow(workflow, .showFloatingPanel), autoSelection: .currentLine)
    var otherWorkflow = workflow
    otherWorkflow.endpointURL = otherPath.baseURL
    let rewritten = SelectionPlan(action: .workflow(otherWorkflow, .showFloatingPanel), autoSelection: .currentLine)
    workflow.requestBodyTemplate = "{{selection.fullText}}"
    let expanded = SelectionPlan(action: .workflow(workflow, .showFloatingPanel), autoSelection: .currentLine)
    workflow.endpointURL = b.baseURL
    let redirected = SelectionPlan(action: .workflow(workflow, .showFloatingPanel), autoSelection: .currentLine)
    let changes: [(SelectionPlan, SelectionPlan?)] = [
        (original, nil), (original, plan([a])), (original, plan([b, a])), (original, plan([otherPath, b])),
        (plan([model]), plan([otherModel])), (before, rewritten),
        (plan([header]), plan([editedHeader])),
        (plan([custom]), plan([otherKey])), (plan([custom]), plan([otherValue])),
        (plan([custom], agent: agent), plan([custom], agent: otherPrompt)),
        (plan([custom], agent: agent), plan([custom], agent: otherOverride)),
        (original, plan([a, b], mode: .replaceSelection)), (original, plan([a, b], compare: true)),
        (original, .init(action: original.action, autoSelection: .currentParagraph)),
        (before, expanded), (expanded, redirected), (expanded, nil)
    ]
    for (initial, changed) in changes {
        for duringRead in [false, true] {
            var current: SelectionPlan? = initial
            var reads = 0
            do {
                _ = try await SelectionPlan.capture(
                    resolve: { () throws(SelectionPlan.Failure) -> SelectionPlan in
                        guard let current else { throw .init("Removed") }
                        return current
                    },
                    activate: {
                        if !duringRead { current = changed }
                        return true
                    },
                    read: { mode, full in
                        #expect(mode == initial.autoSelection)
                        #expect(full == initial.includeFullText)
                        reads += 1
                        current = changed
                        return sampleSelection(raw: "fixture")
                    }
                )
                Issue.record("A stale action could use the selection")
            } catch {
                #expect(error.settings == nil)
                #expect(error.message == tr("选区处理设置已更改，未发送文本。请重新操作。"))
            }
            #expect(reads == (duringRead ? 1 : 0))
        }
    }
}

@MainActor
@Test func validFallbackAndWorkflowsReadOnlyTheRequestedScope() async throws {
    let workflow = CustomWorkflow(name: "Test", endpointURL: "https://a.invalid",
                                  requestBodyTemplate: "{{ selection.fullJSON }}")
    let selectionOnly = CustomWorkflow(name: "Selection", endpointURL: "https://a.invalid",
                                       requestBodyTemplate: "{{ selection.rawText }}")
    let cases: [(SelectionPlan, Bool)] = [
        (plan([service(""), service("http://127.0.0.1:11434/v1")]), false),
        (.init(action: .workflow(selectionOnly, .showFloatingPanel), autoSelection: .currentParagraph), false),
        (.init(action: .workflow(workflow, .appendAfterSelection), autoSelection: .currentLine), true)
    ]
    for (candidate, expectsFull) in cases {
        var reads = 0
        let (action, selection) = try await SelectionPlan.capture(
            resolve: {
                MainActor.preconditionIsolated()
                return candidate
            },
            activate: {
                await Task.yield()
                MainActor.preconditionIsolated()
                return true
            },
            read: { mode, full in
                await Task.yield()
                MainActor.preconditionIsolated()
                #expect(mode == candidate.autoSelection)
                #expect(full == expectsFull)
                reads += 1
                return sampleSelection(raw: "fixture", full: full ? "document" : nil)
            }
        )
        #expect(action == candidate.action)
        #expect(reads == 1)
        #expect((selection.fullText != nil) == expectsFull)
    }
}
