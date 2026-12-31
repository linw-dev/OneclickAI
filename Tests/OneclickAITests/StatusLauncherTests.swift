import AppKit
import Testing
@testable import OneclickAI

@MainActor
private func shortcut(_ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags = [],
                      window: Int = 0) throws -> NSEvent {
    try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window,
                                  context: nil, characters: text, charactersIgnoringModifiers: text,
                                  isARepeat: false, keyCode: code))
}

@Test func statusItemActivationOnlyOpensTheListOrDetails() {
    #expect(StatusItemActivation.resolve(.leftMouseUp, modifiers: []) == .list)
    #expect(StatusItemActivation.resolve(.rightMouseUp, modifiers: []) == .details)
    #expect(StatusItemActivation.resolve(.leftMouseUp, modifiers: .control) == .details)
    #expect(StatusItemActivation.resolve(.leftMouseUp, modifiers: .command) == nil)
    #expect(StatusItemActivation.resolve(.leftMouseDown, modifiers: []) == nil)
    #expect(StatusItemActivation.resolve(.leftMouseDragged, modifiers: []) == nil)
    #expect(StatusItemActivation.resolve(.keyDown, modifiers: []) == .list)
    #expect(StatusItemActivation.resolve(nil, modifiers: []) == .list)
}

@MainActor
@Test func statusLauncherStaysUnderTheButtonAtEitherEdgeOfASecondaryDisplay() {
    let display = CGRect(x: -1250, y: -300, width: 1250, height: 900)
    let empty = StatusCommandCatalog(agents: [], services: [])
    for x: CGFloat in [-1240, -690, -12] {
        let button = CGRect(x: x - 11, y: 601, width: 22, height: 24)
        for size in [StatusSearchView.size(for: empty), StatusSearchView.size(for: MenuPreviewSamples.catalog)] {
            let frame = StatusLauncherLayout.frame(size: size, button: button, visible: display)
            #expect(display.contains(frame))
            #expect(frame.maxY == 598)
            if x == -690 { #expect(frame.midX == x) }
        }
    }
}

@MainActor
@Test func statusLauncherKeysPreserveCompositionAndTextEditing() throws {
    func resolve(_ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags = [],
                 composing: Bool = false) throws -> StatusLauncherInput? {
        StatusLauncherInput.resolve(try shortcut(code, text, flags), composing: composing)
    }
    #expect(try resolve(44, "/") == nil)
    #expect(try resolve(3, "f") == nil)
    #expect(try resolve(3, "f", .command) == .search)
    #expect(try resolve(17, "t", .command) == .manual)
    #expect(try resolve(17, "t", .command, composing: true) == nil)
    #expect(try resolve(19, "2", .command) == .number(1))
    #expect(try resolve(19, "2", .control) == nil)
    #expect(try resolve(123, "\u{f702}") == nil)
    #expect(try resolve(125, "\u{f701}") == .move(1))
    #expect(try resolve(48, "\t", .shift) == .move(-1))
    #expect(try resolve(124, "\u{f703}") == nil)
    #expect(try resolve(36, "\r", composing: true) == nil)
    #expect(try resolve(53, "\u{1b}", composing: true) == nil)
    #expect(try resolve(125, "\u{f701}", composing: true) == nil)
    #expect(try resolve(9, "v", .command) == nil)
    #expect(try resolve(36, "\r") == .run)
    #expect(!StatusLauncherInput.run.allowsRepeat)
}

@MainActor
@Test func statusLauncherSearchResetsOnRefineAndNeverRunsAnEmptyResult() {
    let catalog = StatusCommandCatalog(agents: [], services: [])
    let state = StatusSearchState(catalog: catalog)
    #expect(state.current?.id == .setupAgents)
    state.move(-1)
    #expect(state.current == catalog.visibleActions.last)
    #expect(state.current?.id == .setupWorkflows)
    #expect(state.matches.count == 2)
    state.move(1)
    #expect(state.current == catalog.commands.first)
    state.filter("settings")
    #expect(state.current?.id == .settings)
    state.filter("no-such-action-12345")
    state.move(-1)
    #expect(state.current == nil)
    state.filter("")
    #expect(state.current == catalog.commands.first)
}

@MainActor
@Test func statusLauncherKeepsAdministrativeCommandsSearchableAndHiddenActionsSafe() {
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    service.isEnabled = true
    service.baseURL = "https://example.invalid/v1"
    let workflow = CustomWorkflow(name: "Sync note", endpointURL: "https://workflow.invalid/send")
    let catalog = StatusCommandCatalog(agents: AIAgent.defaults, services: [service], workflows: [workflow])
    let state = StatusSearchState(catalog: catalog)
    let desired: [StatusCommand.ID] = AIAgent.defaults.map { .agent($0.id) } + [.workflow(workflow.id)]
    #expect(state.matches.map(\.id) == desired)
    #expect(!state.matches.contains { $0.id == .quit })
    state.filter("quit")
    #expect(state.current?.id == .quit)
    state.filter(" ")
    #expect(state.matches == catalog.visibleActions)
    let last = state.matches.count - 1
    state.visibleRows = [.agent(AIAgent.translateID)]
    #expect(state.visibleCommand(at: last) == nil)
    #expect(state.current?.id == .workflow(workflow.id))
    state.visibleRows = [.workflow(workflow.id)]
    #expect(state.visibleCommand(at: last)?.id == .workflow(workflow.id))
    let httpOnly = StatusCommandCatalog(agents: [], services: [], workflows: [workflow])
    #expect(httpOnly.visibleActions.map(\.id) == [.workflow(workflow.id)])
    let busy = StatusCommandCatalog(agents: [], services: [], isProcessing: true)
    #expect(busy.visibleActions.map(\.id) == [.cancel])
    #expect(!busy.commands.contains { $0.id == .manual })
    #expect(StatusSearchView.size(for: busy).height < StatusSearchView.size(for: catalog).height)
}

/// Opt-in WindowServer smoke test. Synthetic events go directly to our panel,
/// commands only append to an array, and no system permissions are requested.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_MENU_WINDOW"] == "1"))
func statusLauncherNativeWindow() async throws {
    _ = NSApplication.shared
    let display = try #require(NSScreen.main?.visibleFrame)
    let button = CGRect(x: display.midX - 10, y: display.maxY, width: 20, height: 24)
    let panel = StatusLauncherPanel()
    defer { panel.dismissLauncher(); panel.close() }
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    service.isEnabled = true
    service.baseURL = "https://example.invalid/v1"
    let catalog = StatusCommandCatalog(agents: AIAgent.defaults, services: [service])
    let snapshot = StatusLauncherPanel.Context(catalog: catalog, application: "TextEdit", mode: tr("仅预览"),
                                              buttonFrame: button, visibleFrame: display)
    var actions: [StatusCommand.ID] = []
    panel.onAction = { id, _ in actions.append(id); panel.dismissLauncher() }
    defer { panel.onAction = nil }
    func key(_ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags = []) throws {
        panel.sendEvent(try shortcut(code, text, flags, window: panel.windowNumber))
    }
    panel.present(snapshot)
    try await waitForAppState { panel.isKeyWindow }
    try await waitForAppState { panel.firstResponder is NSTextView }
    #expect(panel.frame.size == StatusSearchView.size(for: catalog))
    let list = try #require(panel.contentView)
    try key(3, "f")
    try await waitForAppState { (panel.firstResponder as? NSTextView)?.string == "f" }
    try key(53, "\u{1b}")
    try await waitForAppState { (panel.firstResponder as? NSTextView)?.string == "" && panel.visibleActionCount >= 2 }
    #expect(panel.contentView === list && panel.isKeyWindow && actions.isEmpty)
    try key(125, "\u{f701}")
    try key(36, "\r")
    #expect(actions == [.agent(AIAgent.polishID)])
    #expect(!panel.isVisible && panel.visibleActionCount == 0)

    panel.present(snapshot)
    try await waitForAppState { panel.firstResponder is NSTextView && panel.isKeyWindow && panel.visibleActionCount >= 3 }
    #expect((panel.firstResponder as? NSTextView)?.string == "")
    try key(20, "3", .command)
    #expect(actions == [.agent(AIAgent.polishID), .agent(AIAgent.summaryID)])

    panel.present(snapshot)
    try await waitForAppState { panel.firstResponder is NSTextView && panel.isKeyWindow }
    try key(44, "/")
    try await waitForAppState { (panel.firstResponder as? NSTextView)?.string == "/" }
    try key(53, "\u{1b}")
    #expect(panel.isVisible && (panel.firstResponder as? NSTextView)?.string == "")
    try key(53, "\u{1b}")
    #expect(!panel.isVisible && actions.count == 2)

    panel.present(snapshot)
    try await waitForAppState { panel.firstResponder is NSTextView && panel.isKeyWindow }
    try key(17, "t", .command)
    #expect(!panel.isVisible && actions.count == 3 && actions.last == .manual)
}
