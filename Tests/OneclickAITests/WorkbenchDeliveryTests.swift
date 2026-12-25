import Combine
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

@MainActor
private final class HeldWorkbenchPreviews: DeviceTextModel {
    private(set) var callbacks = [OpenAICompatibleService.Preview]()
    private(set) var returned = Set<Int>()
    private var pending = [Int: CheckedContinuation<String, Error>]()

    func status() async -> DeviceModelStatus { .available }

    func generate(text: String, agent: AIAgent,
                  onPreview: @escaping @MainActor @Sendable (String) -> Void) async throws -> String {
        let index = callbacks.count
        callbacks.append(onPreview)
        defer { returned.insert(index) }
        return try await withCheckedThrowingContinuation { pending[index] = $0 }
    }

    func finish(_ index: Int, text: String? = nil) {
        guard let reply = pending.removeValue(forKey: index) else { return }
        if let text { reply.resume(returning: text) }
        else { reply.resume(throwing: AIServiceError.emptyResponse) }
    }

    func drain() {
        for index in callbacks.indices { finish(index) }
    }
}

@MainActor
@Test func retainedWorkbenchCallbacksRetireBeforePublishingFailure() async throws {
    let device = HeldWorkbenchPreviews()
    let model = WorkbenchModel(deviceModel: device)
    model.select(.onDevice)
    await model.checkDeviceModel()
    model.edit("输入稿。")
    var failures = 0
    let errors = model.$issue.compactMap { $0 }.sink { _ in
        // @Published sends the failure before isRunning has been reset.
        failures += 1
        device.callbacks.last?("已经失败的请求又发来旧稿")
    }
    defer {
        errors.cancel()
        model.stop()
        device.drain()
    }

    model.runOnDevice(agent: AIAgent.defaults[0])
    try await waitForAppState { device.callbacks.count == 1 }
    let old = device.callbacks[0]
    old("取消前的片段")
    model.stop()
    old("取消后")
    #expect(model.stopped && model.result == "取消前的片段" && model.resultForCopy() == nil)

    model.runOnDevice(agent: AIAgent.defaults[0])
    try await waitForAppState { device.callbacks.count == 2 }
    old("重试期间")
    #expect(model.result.isEmpty && model.isRunning)
    device.finish(0)
    try await waitForAppState { device.returned.contains(0) }
    let current = device.callbacks[1]
    current("失败前的片段")
    old("已取消的任务结束")
    #expect(model.isRunning && model.result == "失败前的片段")
    device.finish(1)
    try await waitForAppState { !model.isRunning }
    current("失败之后")
    #expect(failures == 1 && model.issue != nil && model.stopped)
    #expect(model.result == "失败前的片段" && model.resultCount == "失败前的片段".count)
    #expect(model.input == "输入稿。" && model.resultForCopy() == nil && !model.useResultAsInput())

    model.runOnDevice(agent: AIAgent.defaults[0])
    try await waitForAppState { device.callbacks.count == 3 }
    current("上次失败后的迟到片段")
    #expect(model.result.isEmpty && model.issue == nil)
    device.finish(2, text: "成功稿。")
    try await waitForAppState { !model.isRunning }
    device.callbacks[2]("成功之后")
    #expect(model.resultForCopy() == "成功稿。")
}

@MainActor
@Test(arguments: [false, true])
func previewObserversCannotInterruptAFrame(throughCount: Bool) async throws {
    let device = HeldWorkbenchPreviews()
    let model = WorkbenchModel(deviceModel: device)
    model.select(.onDevice)
    await model.checkDeviceModel()
    model.edit("输入稿。")
    defer {
        model.stop()
        device.drain()
    }
    model.runOnDevice(agent: AIAgent.defaults[0])
    try await waitForAppState { device.callbacks.count == 1 }
    let preview = device.callbacks[0]
    preview("甲")

    let frame = "甲乙丙丁戊己庚辛"
    let signal = throughCount
        ? model.$resultCount.map { $0 == frame.count }.eraseToAnyPublisher()
        : model.$result.map { $0 == frame }.eraseToAnyPublisher()
    var interrupted = false
    let observer = signal.sink { ready in
        guard ready, !interrupted else { return }
        interrupted = true
        preview("abcdefg")
    }
    defer { observer.cancel() }

    preview(frame)
    #expect(interrupted && model.result == frame && model.resultCount == frame.count)
    let next = frame + "明"
    preview(next)
    #expect(model.result == next && model.resultCount == next.count)
    preview(next)
    #expect(model.resultCount == next.count)
    device.finish(0, text: next)
    try await waitForAppState { !model.isRunning }
    #expect(model.resultForCopy() == next && model.resultCount == next.count)
}
