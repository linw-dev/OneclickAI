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

@Test func statusLauncherDragRequiresARealDragAndAHitInsideAVisibleSector() {
    let origin = CGPoint(x: -412, y: 801)
    let frame = CGRect(x: -622, y: 508, width: 420, height: 280)
    let center = CGPoint(x: -412, y: 628)
    var press = StatusItemPress(origin: origin)
    press.track(CGPoint(x: -411, y: 798))
    #expect(press.release(at: origin, frame: frame) == .show)
    press.track(center)
    #expect(press.release(at: center, frame: frame) == .select(2))
    #expect(press.release(at: CGPoint(x: -559, y: 734), frame: frame) == .select(0))
    #expect(press.release(at: CGPoint(x: -412, y: 545), frame: frame) == .dismiss)
    #expect(press.release(at: CGPoint(x: -412, y: 785), frame: frame) == .dismiss)
    #expect(press.release(at: origin, frame: frame) == .dismiss)
}

@Test func statusLauncherStaysUnderTheButtonAtEitherEdgeOfASecondaryDisplay() {
    let display = CGRect(x: -1250, y: -300, width: 1250, height: 900)
    for x: CGFloat in [-1240, -690, -12] {
        let button = CGRect(x: x - 11, y: 601, width: 22, height: 24)
        for size in [StatusFanGeometry.size, CGSize(width: 420, height: 356)] {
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
                 search: Bool = false, composing: Bool = false) throws -> StatusLauncherInput? {
        StatusLauncherInput.resolve(try shortcut(code, text, flags), searching: search, composing: composing)
    }
    #expect(try resolve(44, "/") == .search)
    #expect(try resolve(44, "/", search: true) == nil)
    #expect(try resolve(3, "f") == .type)
    #expect(try resolve(3, "f", .command) == .search)
    #expect(try resolve(17, "t", .command, search: true) == .manual)
    #expect(try resolve(17, "t", .command, search: true, composing: true) == nil)
    #expect(try resolve(19, "2", .command) == .number(1))
    #expect(try resolve(19, "2", .control) == nil)
    #expect(try resolve(124, "\u{f703}") == .step(1))
    #expect(try resolve(124, "\u{f703}", search: true) == nil)
    #expect(try resolve(36, "\r", search: true, composing: true) == nil)
    #expect(try resolve(53, "\u{1b}", search: true, composing: true) == nil)
    #expect(try resolve(125, "\u{f701}", search: true, composing: true) == nil)
    #expect(try resolve(9, "v", .command, search: true) == nil)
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
    #expect(StatusLauncherLayout.next(in: catalog.fan, from: 4, step: 1) == 0)
    #expect(StatusLauncherLayout.next(in: catalog.fan, from: 0, step: -1) == 4)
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
                                              historyCount: 0, recording: false, buttonFrame: button, visibleFrame: display)
    var actions: [StatusCommand.ID] = []
    panel.onAction = { id, _ in actions.append(id); panel.dismissLauncher() }
    defer { panel.onAction = nil }
    func key(_ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags = []) throws {
        panel.sendEvent(try shortcut(code, text, flags, window: panel.windowNumber))
    }
    panel.present(snapshot, pressOrigin: nil)
    try await waitForAppState { panel.isKeyWindow }
    try await waitForAppState { panel.firstResponder is NSTextView }
    #expect(panel.frame.size == StatusSearchView.size(for: catalog))
    panel.showFan()
    let fan = try #require(panel.contentView)
    try key(3, "f")
    try await waitForAppState { (panel.firstResponder as? NSTextView)?.string == "f" }
    try key(53, "\u{1b}")
    #expect(panel.contentView === fan && panel.isKeyWindow)
    try key(44, "/")
    try await waitForAppState { panel.firstResponder is NSTextView && panel.visibleActionCount >= 2 }
    try key(125, "\u{f701}")
    try key(36, "\r")
    #expect(actions == [.agent(AIAgent.polishID)])
    #expect(!panel.isVisible)
    let origin = CGPoint(x: button.midX, y: button.midY)
    panel.present(snapshot, pressOrigin: origin)
    #expect(panel.contentView === fan)
    let end = CGPoint(x: panel.frame.midX, y: panel.frame.maxY - 160)
    panel.dragStatusItem(to: end)
    panel.releaseStatusItem(at: end)
    #expect(actions.last == .agent(AIAgent.translateID))
    panel.present(snapshot, pressOrigin: nil)
    try await waitForAppState { panel.isKeyWindow }
    panel.showFan()
    try key(20, "3", .command)
    #expect(actions.count == 2 && panel.isVisible)
    try key(44, "/")
    try await waitForAppState { panel.visibleActionCount >= 3 }
    try key(20, "3", .command)
    #expect(actions.last == .agent(AIAgent.summaryID))
    #expect(actions.count == 3)

    // Exercise the same NSView used over the status button, with a private
    // offscreen window. All pointer coordinates are relative to this window.
    let owner = NSWindow(contentRect: button, styleMask: .borderless, backing: .buffered, defer: false)
    owner.isReleasedWhenClosed = false
    defer { owner.close() }
    let anchor = NSButton(frame: CGRect(origin: .zero, size: button.size))
    owner.contentView = anchor
    let gestures = StatusItemGestureView(frame: anchor.bounds)
    anchor.addSubview(gestures)
    gestures.press = { panel.present(snapshot, pressOrigin: $0) }
    gestures.drag = { panel.dragStatusItem(to: $0) }
    gestures.release = { panel.releaseStatusItem(at: $0) }
    func mouse(_ type: NSEvent.EventType, _ screenPoint: CGPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: type, location: owner.convertPoint(fromScreen: screenPoint),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: owner.windowNumber,
            context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
    }
    #expect(anchor.hitTest(owner.convertPoint(fromScreen: origin)) === gestures)
    gestures.mouseDown(with: try mouse(.leftMouseDown, origin))
    gestures.mouseUp(with: try mouse(.leftMouseUp, origin))
    #expect(panel.isVisible && actions.count == 3)
    try await waitForAppState { panel.firstResponder is NSTextView && panel.isKeyWindow }
    #expect(panel.frame.size == StatusSearchView.size(for: catalog))
    try key(53, "\u{1b}")
    #expect(!panel.isVisible && actions.count == 3)
    gestures.mouseDown(with: try mouse(.leftMouseDown, origin))
    gestures.mouseDragged(with: try mouse(.leftMouseDragged, end))
    gestures.mouseUp(with: try mouse(.leftMouseUp, end))
    #expect(actions.count == 4 && actions.last == .agent(AIAgent.translateID))
    gestures.mouseDown(with: try mouse(.leftMouseDown, origin))
    gestures.mouseDragged(with: try mouse(.leftMouseDragged, end))
    gestures.mouseUp(with: try mouse(.leftMouseUp, origin))
    #expect(!panel.isVisible && actions.count == 4)

    // A release without an intervening drag event cannot run a hidden sector.
    panel.present(snapshot, pressOrigin: origin)
    panel.releaseStatusItem(at: end)
    #expect(!panel.isVisible && actions.count == 4)
    panel.present(snapshot, pressOrigin: nil)
    try await waitForAppState { panel.firstResponder is NSTextView && panel.isKeyWindow }
    try key(17, "t", .command)
    #expect(!panel.isVisible && actions.count == 5 && actions.last == .manual)
}
