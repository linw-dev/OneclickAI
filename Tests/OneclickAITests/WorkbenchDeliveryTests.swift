import Foundation
import Testing
@testable import OneclickAI

/// A producer can retain the preview closure after returning a final answer.
/// Its last callback must never turn a completed result back into a preview.
private actor LatePreviewDevice: DeviceTextModel {
    let fail: Bool
    private var send: (@MainActor @Sendable (String) -> Void)?

    init(fail: Bool) { self.fail = fail }

    func status() async -> DeviceModelStatus { .available }

    func generate(text: String, agent: AIAgent,
                  onPreview: @escaping @MainActor @Sendable (String) -> Void) async throws -> String {
        send = onPreview
        await onPreview("Draft")
        if fail { throw CocoaError(.fileReadUnknown) }
        return "Complete answer"
    }

    func deliverLatePreview() async { await send?("Late draft") }
}

@MainActor
@Test(arguments: [false, true])
func finishedRequestsIgnoreLatePreviews(fail: Bool) async throws {
    let device = LatePreviewDevice(fail: fail)
    let model = WorkbenchModel(deviceModel: device)
    model.select(.onDevice)
    await model.checkDeviceModel()
    model.edit("Original input")
    model.runOnDevice(agent: AIAgent.defaults[0])
    try await waitForAppState { !model.isRunning }
    await device.deliverLatePreview()
    let expected = fail ? "Draft" : "Complete answer"
    #expect(model.result == expected && model.resultCount == expected.count)
    #expect(model.resultForCopy() == (fail ? nil : expected))
    #expect(model.reviewResult()?.result == (fail ? nil : expected))
    #expect(model.input == "Original input")
}

@MainActor
@Test(arguments: [
    nil, // Keep the stream open until the user stops it.
    "", // Unexpected EOF.
    "event: error\ndata: {}\n\ndata: [DONE]",
    "data: {\"choices\":[{\"finish_reason\":\"length\"}]}\n\ndata: [DONE]",
] as [String?])
func workbenchInterruptedDelivery(ending: String?) async throws {
    let source = "Please send the updated draft."
    let preview = "unfinished"
    let mock = MockTransport([
        .init(200, try sse(preview) + "\n\n" + (ending ?? ""), holdOpen: ending == nil),
        .init(200, try sse("fresh") + "\n\ndata: [DONE]"),
    ])
    let service = mock.provider()
    let agent = AIAgent.defaults[0]
    let model = WorkbenchModel()
    model.select(.agent)
    model.edit(source)
    model.run(agent: agent, service: service, session: mock.session)
    if ending == nil {
        try await waitForAppState { model.result == preview }
        #expect(!model.hasCompletedResult && model.resultForCopy() == nil)
        #expect(!model.useResultAsInput())
        #expect(model.isRunning && model.input == source)
        model.stop()
    }
    try await waitForAppState { !model.isRunning }
    #expect(model.stopped && (model.issue == nil) == (ending == nil))
    #expect(!model.hasCompletedResult && model.resultForCopy() == nil)
    #expect(!model.hasCompletedChanges && model.reviewResult() == nil)
    #expect(!model.useResultAsInput())
    #expect(model.result == preview && model.input == source && !model.canRestore)
    #expect(mock.calls.count == 1)

    model.run(agent: agent, service: service, session: mock.session)
    #expect(model.isRunning && model.result.isEmpty && model.issue == nil && !model.stopped)
    try await waitForAppState { !model.isRunning }
    #expect(mock.calls.count == 2)
    let messages = try #require(mock.calls.last?.json?["messages"] as? [[String: String]])
    #expect(messages.last?["content"] == source)
    #expect(model.hasCompletedResult && model.resultForCopy() == "fresh")
    #expect(model.hasCompletedChanges && model.reviewResult()?.result == "fresh")
    #expect(model.useResultAsInput())
    #expect(model.input == "fresh" && model.canRestore && model.resultForCopy() == nil)
    model.restoreInput()
    #expect(model.input == source)
}

@MainActor
@Test(arguments: ["Café", "Cafe\u{301}"])
func workbenchCanCopyUnchangedResultsAndApplyByteChanges(response: String) async throws {
    let source = "Café"
    let mock = MockTransport([.init(200, try sse(response) + "\n\ndata: [DONE]")])
    let model = WorkbenchModel()
    model.select(.agent)
    model.edit(source)
    model.run(agent: AIAgent.defaults[0], service: mock.provider(), session: mock.session)
    try await waitForAppState { !model.isRunning }
    let copied = try #require(model.resultForCopy())
    #expect(copied.utf8.elementsEqual(response.utf8))
    let changed = !source.utf8.elementsEqual(response.utf8)
    #expect(model.hasCompletedChanges == changed)
    #expect(model.useResultAsInput() == changed)
    #expect(model.input.utf8.elementsEqual(response.utf8))
}
