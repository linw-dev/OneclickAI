import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

private actor TestDeviceModel: DeviceTextModel {
    let availability: DeviceModelStatus
    let delay: Duration
    private(set) var inputs: [String] = []

    init(status: DeviceModelStatus = .available, delay: Duration = .zero) {
        availability = status
        self.delay = delay
    }
    func status() async -> DeviceModelStatus { availability }

    func generate(text: String, agent: AIAgent,
                  onPreview: @escaping @MainActor @Sendable (String) -> Void) async throws -> String {
        inputs.append(text)
        await onPreview("Some")
        try await Task.sleep(for: delay)
        await onPreview("Something")
        return "Something new"
    }
}

@MainActor
@Test func localChainsReorderWithoutLosingTheDraft() async throws {
    let model = WorkbenchModel()
    let text = "red    tea\nred tea\n 冰    茶 \n"
    model.edit(text)
    model.setSteps([.cleanSpacing, .uniqueLines])
    try await waitForAppState { model.result == "red tea\n冰 茶\n" }
    #expect(model.command == "oneclick clean-spacing unique-lines")
    #expect(!model.canRestore && model.input == text)
    model.setSteps([.uniqueLines, .cleanSpacing])
    try await waitForAppState { model.result == "red tea\nred tea\n冰 茶\n" }
    model.setSteps([])
    model.setSteps([.cleanSpacing, .cleanSpacing])
    model.setSteps([.cleanSpacing, .formatJSON])
    #expect(model.steps == [.uniqueLines, .cleanSpacing])
    model.replaceInput(with: model.result)
    model.restoreInput()
    #expect(model.input == text)
    model.select(.formatJSON)
    try await waitForAppState { model.issue != nil }
    #expect(model.result.isEmpty && model.issue?.contains("JSON") == true)
}

@MainActor
@Test func deviceRunsRequireExplicitInputAndCannotUseHTTP() async throws {
    let device = TestDeviceModel()
    let workbench = WorkbenchModel(deviceModel: device)
    let mock = MockTransport([])
    let agent = AIAgent.defaults[2]
    workbench.runOnDevice(agent: agent)
    workbench.select(.onDevice)
    workbench.edit("private draft")
    workbench.runOnDevice(agent: agent)
    await workbench.checkDeviceModel()
    #expect(await device.inputs.isEmpty)
    workbench.run(agent: agent, service: mock.provider(), session: mock.session)
    workbench.runOnDevice(agent: agent)
    try await waitForAppState { !workbench.isRunning }
    #expect(workbench.result == "Something new")
    #expect(await device.inputs == ["private draft"])
    #expect(mock.calls.isEmpty)
    workbench.edit(String(repeating: "文", count: 12_001))
    workbench.runOnDevice(agent: agent)
    #expect(workbench.exceedsAgentLimit && !workbench.isRunning)
    #expect(await device.inputs.count == 1)
}

@MainActor
@Test func unavailableModelHasNoRemoteFallback() async {
    for status in [DeviceModelStatus.disabled, .unsupported, .needsOS, .needsSDK, .preparing, .unavailable] {
        let device = TestDeviceModel(status: status)
        let workbench = WorkbenchModel(deviceModel: device)
        workbench.select(.onDevice)
        await workbench.checkDeviceModel()
        #expect(!workbench.canRunOnDevice && workbench.deviceStatus == status && !status.hint.isEmpty)
        workbench.runOnDevice(agent: AIAgent.defaults[0])
        #expect(!workbench.isRunning && workbench.result.isEmpty)
        #expect(await device.inputs.isEmpty)
    }
}

@MainActor
@Test func stoppingPreservesDevicePreviewAndChangingModeDiscardsLateResults() async throws {
    let device = TestDeviceModel(delay: .seconds(5))
    let workbench = WorkbenchModel(deviceModel: device)
    workbench.select(.onDevice)
    await workbench.checkDeviceModel()
    workbench.edit("Keep this.")
    workbench.runOnDevice(agent: AIAgent.defaults[0])
    try await waitForAppState { workbench.result == "Some" }
    workbench.stop()
    #expect(workbench.result == "Some" && !workbench.isRunning && workbench.stopped)
    #expect(workbench.resultForCopy() == nil && !workbench.useResultAsInput())
    #expect(workbench.input == "Keep this.")

    // Native selection still lets the user keep just the text they chose.
    let scroll = NativeTextPane.makeScrollView()
    scroll.frame = NSRect(x: 0, y: 0, width: 400, height: 260)
    NativeTextPane(text: workbench.result, monospaced: false).apply(to: scroll)
    let view = try #require(scroll.documentView as? NSTextView)
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    view.setSelectedRange(NSRange(location: 0, length: 2))
    #expect(view.isSelectable && !view.isEditable)
    #expect(view.selectedRange() == NSRange(location: 0, length: 2))
    #expect(view.writeSelection(to: board, types: view.writablePasteboardTypes))
    #expect(board.string(forType: .string) == "So")

    workbench.runOnDevice(agent: AIAgent.defaults[0])
    try await waitForAppState { workbench.result == "Some" }
    workbench.select(.local)
    try await waitForAppState { workbench.result == "Keep this." }
    #expect(workbench.issue == nil && !workbench.isRunning)
    #expect(workbench.resultForCopy() == "Keep this.")
}

@MainActor
@Test func servicesImportUsesOnlyTheSuppliedPasteboardAndAlwaysPreviewsLocally() async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let model = WorkbenchModel()
    let service = SelectionService { model.receiveSelection($0) }
    #expect(service.responds(to: NSSelectorFromString("openSelection:userData:error:")))
    model.select(.agent)
    model.edit("unsaved draft")
    var error: NSString?
    service.openSelection(board, userData: nil, error: &error)
    #expect(error != nil && model.input == "unsaved draft")
    error = nil
    let text = "Selected\nparagraph. 🪶"
    #expect(board.setString(text, forType: .string))
    let count = board.changeCount
    service.openSelection(board, userData: nil, error: &error)
    try await waitForAppState { model.result == "Selected paragraph. 🪶" }
    #expect(error == nil && model.input == text && model.mode == .local)
    #expect(!model.isRunning && !model.showingExample)
    #expect(board.changeCount == count && board.string(forType: .string) == text)
    model.restoreInput()
    #expect(model.input == "unsaved draft" && model.mode == .local)
}

/// Explicit hardware smoke test. Never sends a real selection or uses HTTP.
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_DEVICE_CHECK"] == "1"))
func deviceModelHardwareCheck() async throws {
    let model = AppleTextModel()
    let status = await model.status()
    print("Apple on-device model availability: \(status)")
    guard status == .available else { return }
    let agent = AIAgent(id: UUID(), name: "Demo", systemPrompt: "Summarize the text in one short sentence.",
                        temperature: 0, maxTokens: 128)
    let value = try await model.generate(text: "Our team will review the new design at noon on Friday.",
                                         agent: agent, onPreview: { _ in })
    #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    print("On-device generation completed with \(value.count) characters.")
}

@MainActor
@Test func offlineMenuOpensTheSelectedToolAndRestoresBothDraftsWithoutSubmittingText() async throws {
    let device = TestDeviceModel()
    let workbench = WorkbenchModel(deviceModel: device)
    for action in LocalTextAction.allCases {
        #expect(workbench.openOffline(.tool(action)))
        #expect(workbench.mode == .local && workbench.steps == [action])
        #expect(workbench.showingExample && workbench.input == action.example)
    }
    #expect(workbench.openOffline(.compare))
    #expect(workbench.mode == .compare && workbench.comparison.pair.isSample)
    workbench.comparison.edit("A", side: .original, replacingAll: true)
    workbench.comparison.edit("B", side: .revision)
    workbench.select(.onDevice)
    workbench.edit("Private   text")
    #expect(workbench.openOffline(.tool(.cleanSpacing)))
    try await waitForAppState { workbench.result == "Private text" }
    #expect(workbench.input == "Private   text" && !workbench.showingExample)
    #expect(workbench.openOffline(.compare))
    #expect(workbench.comparison.pair.original == "A" && workbench.comparison.pair.revision == "B")
    #expect(workbench.openOffline(.compare))
    #expect(await device.inputs.isEmpty)
    workbench.stop()
}

@MainActor
@Test func settingsCommandsWaitForAnActiveWorkbenchAndAllowReturningToIt() async throws {
    let model = WorkbenchModel(deviceModel: TestDeviceModel())
    defer { model.stop() }
    #expect(SettingsWindowController.canNavigate(hasSheet: false, leaving: model))
    #expect(!SettingsWindowController.canNavigate(hasSheet: true, leaving: model))
    #expect(!SettingsWindowController.canNavigate(hasSheet: true, leaving: nil))

    model.select(.onDevice)
    await model.checkDeviceModel()
    model.edit("Keep this draft.")
    model.runOnDevice(agent: AIAgent.defaults[0])
    try #require(model.isRunning)
    #expect(!SettingsWindowController.canNavigate(hasSheet: false, leaving: model))
    #expect(SettingsWindowController.canNavigate(hasSheet: false, leaving: nil))
    try await waitForAppState { !model.isRunning }
    #expect(model.result == "Something new" && model.input == "Keep this draft.")
    #expect(SettingsWindowController.canNavigate(hasSheet: false, leaving: model))
}

@MainActor
@Test func settingsTabsRestoreTheVisibleSelectionUntilTheEditorIsReady() async throws {
    let model = WorkbenchModel(deviceModel: TestDeviceModel())
    defer { model.stop() }
    var current = SettingsTab.workbench
    var writes = [SettingsTab]()
    var sheet = false
    var hints = 0
    let selected = Binding(get: { current }, set: { current = $0; writes.append($0) })
    let tabs = SettingsView.tabSelection(selected, workbench: model, hasSheet: { sheet }) { hints += 1 }

    model.select(.onDevice)
    await model.checkDeviceModel()
    model.edit("Keep this draft.")
    model.runOnDevice(agent: AIAgent.defaults[0])
    try #require(model.isRunning)
    tabs.wrappedValue = .workbench
    #expect(writes.isEmpty && hints == 0)
    tabs.wrappedValue = .general
    #expect(writes == [.workbench] && hints == 1)
    #expect(model.isRunning && !model.stopped)
    model.stop()
    tabs.wrappedValue = .general
    #expect(current == .general)

    sheet = true
    tabs.wrappedValue = .workbench
    #expect(current == .general && hints == 1)
    sheet = false
    tabs.wrappedValue = .history
    tabs.wrappedValue = .workbench
    #expect(current == .workbench && model.input == "Keep this draft.")
    #expect(writes == [.workbench, .general, .general, .history, .workbench])
}

@MainActor
@Test func comparingDuringGenerationDoesNotPresentAnIncompleteDraft() async throws {
    let device = TestDeviceModel(delay: .seconds(5))
    let workbench = WorkbenchModel(deviceModel: device)
    workbench.select(.onDevice)
    workbench.edit("Original")
    await workbench.checkDeviceModel()
    workbench.runOnDevice(agent: AIAgent.defaults[0])
    try await waitForAppState { workbench.result == "Some" }
    #expect(workbench.reviewResult() == nil)
    #expect(!workbench.openOffline(.drafts(original: "Other", revision: "Pending")))
    #expect(!workbench.openOffline(.compare))
    #expect(!workbench.openOffline(.tool(.cleanSpacing)))
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let selection = "Private selection"
    try #require(board.setString(selection, forType: .string))
    let count = board.changeCount
    let service = SelectionService { workbench.receiveSelection($0) }
    var error: NSString?
    service.openSelection(board, userData: nil, error: &error)
    let message = try #require(error as String?)
    #expect(!message.isEmpty && !message.contains(selection) && !message.contains("Original"))
    #expect(workbench.result == "Some" && !workbench.canRestore && board.changeCount == count)
    #expect(workbench.mode == .onDevice && workbench.isRunning && workbench.input == "Original")
    workbench.select(.compare)
    #expect(!workbench.isRunning && workbench.comparison.pair.revision.isEmpty)
    #expect(workbench.comparison.pair.original == "Original")
    #expect(workbench.reviewResult() == nil)
    error = nil
    service.openSelection(board, userData: nil, error: &error)
    #expect(error == nil && workbench.input == selection && workbench.mode == .local)
    #expect(workbench.comparison.pair.original == "Original" && board.changeCount == count)
    workbench.restoreInput()
    #expect(workbench.input == "Original")
    workbench.stop()
}
