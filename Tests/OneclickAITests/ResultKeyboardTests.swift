import AppKit
import KeyboardShortcuts
import Testing
@testable import OneclickAI

@MainActor
private func key(_ key: KeyboardShortcuts.Key, _ flags: NSEvent.ModifierFlags = [],
                 repeated: Bool = false, window: NSWindow? = nil) throws -> NSEvent {
    let text: String = switch key {
    case .tab: "\t"
    case .return: "\r"
    case .slash: "/"
    case .space: " "
    case .escape: "\u{1b}"
    default: "c"
    }
    return try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
        windowNumber: window?.windowNumber ?? 0, context: nil, characters: text,
        charactersIgnoringModifiers: text, isARepeat: repeated, keyCode: UInt16(key.rawValue)
    ))
}

@MainActor
@Test func resultKeyboardUsesIntendedActionRegardlessOfButtonOrderOrPreview() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    var log = [String]()
    var snapshot = ResultPanelModel(
        title: "A", subtitle: "", text: "Shown", actionText: "Body", statusText: "", statusSymbol: "sparkles",
        primaryWriteMode: .appendAfterSelection, dockAction: .replace,
        primaryActionTitle: "Append", onPrimaryAction: { log.append("append " + $0) },
        secondaryActionTitle: "Replace", onSecondaryAction: { log.append("replace " + $0) }, onClose: {})
    panel.apply(snapshot: snapshot)
    #expect(panel.preferredDockCommand == .secondary)
    let append = try key(.return, [.shift, .command])
    let replace = try key(.return, [.option, .command])
    let copy = try key(.c, [.shift, .command])
    func run(_ event: NSEvent, conflict: Bool = false) -> Bool {
        panel.handleKey(event, inEditor: false, hasMarkedText: false, conflicts: { _ in conflict }, escape: {})
    }
    #expect(run(copy))
    #expect(board.string(forType: .string) == "Shown")
    #expect(run(append))
    #expect(run(replace))
    #expect(!run(replace, conflict: true))
    #expect(try !run(key(.c, .command)))
    #expect(try run(key(.return, [.option, .command], repeated: true)))
    panel.pendingWrite = panel.writeTarget
    #expect(run(replace))
    panel.pendingWrite = nil
    panel.reportWriteBack(.unconfirmed)
    #expect(run(append))
    panel.command(.primary)()
    panel.preview(.writeBack)
    #expect(run(copy))
    #expect(board.string(forType: .string) == "Body")
    snapshot.primaryWriteMode = nil
    snapshot.primaryActionTitle = "Close"
    snapshot.onPrimaryAction = { _ in log.append("close") }
    panel.apply(snapshot: snapshot)
    #expect(run(replace))
    #expect(run(append))
    #expect(log == ["append Body", "replace Body"])
    panel.clearContent()
}

@MainActor
@Test func resultKeyboardWaitsForExplicitStopAndNeverQueuesAWrite() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let panel = ResultPanelState(clipboard: PasteboardManager(pasteboard: board))
    panel.configureLoading(title: "A", subtitle: "", summaryText: "Source", statusText: "",
                           isPinned: false, actionLayout: .followMouse, primaryWriteMode: .replaceSelection,
                           primaryActionTitle: "Replace", preferredWidth: 560, maxPanelHeight: 520)
    var writes = [String]()
    panel.onPrimaryAction = { writes.append($0) }
    panel.onActionExecuted = { [weak panel] in panel?.keepPartialResult() }
    panel.upsertServiceGroup(id: UUID(), serviceName: "A", contentText: "Live", order: 0, isStreaming: true)
    func run(_ event: NSEvent) {
        _ = panel.handleKey(event, inEditor: false, hasMarkedText: false, escape: {})
    }
    let write = try key(.return, [.option, .command])
    run(write)
    panel.command(.primary)()
    #expect(writes.isEmpty && panel.phase == .loading)
    run(try key(.tab))
    #expect(panel.keyboard.target == .copy)
    run(try key(.space))
    #expect(board.string(forType: .string) == "Live")
    run(try key(.tab, .shift))
    #expect(panel.keyboard.target == .stop)
    run(try key(.space))
    #expect(panel.phase == .completed && writes.isEmpty)
    run(write)
    #expect(writes == ["Live"])
    panel.clearContent()
}

@MainActor
@Test func resultKeyboardLeavesEditingAndMarkedTextAloneAndPreservesDrafts() throws {
    let panel = ResultPanelState()
    var closed = 0
    let snapshot = ResultPanelModel(
        title: "A", subtitle: "", text: "Result", statusText: "", statusSymbol: "sparkles",
        inlinePromptPlaceholder: "Refine", onInlinePromptSubmit: { _, _ in Issue.record("Unexpected send") },
        primaryActionTitle: "", secondaryActionTitle: nil, onSecondaryAction: nil, onClose: {})
    panel.apply(snapshot: snapshot)
    func run(_ event: NSEvent, marked: Bool = false) -> Bool {
        panel.handleKey(event, inEditor: panel.keyboard.editing, hasMarkedText: marked, escape: { closed += 1 })
    }
    #expect(try run(key(.slash)))
    panel.inlinePromptText = "改短一点"
    let escape = try key(.escape)
    #expect(!run(escape, marked: true))
    #expect(try !run(key(.return), marked: true))
    #expect(try !run(key(.c, .command)))
    #expect(try !run(key(.slash)))
    #expect(try !run(key(.return)))
    #expect(try run(key(.return, [.shift, .command])))
    #expect(panel.keyboard.editing && closed == 0)
    #expect(run(escape))
    #expect(!panel.keyboard.editing && panel.inlinePromptText == "改短一点")
    #expect(try run(key(.escape, repeated: true)))
    #expect(closed == 0)
    #expect(run(escape))
    #expect(closed == 1)
    panel.clearContent()
}

@MainActor
@Test func resultKeyboardBrowsesWithoutChangingTheAdoptedTextUntilSpace() throws {
    let panel = ResultPanelState()
    let groups = [
        ResultPanelServiceGroup(serviceName: "A", contentText: "First", isPrimary: true),
        ResultPanelServiceGroup(serviceName: "B", contentText: "Failure", isError: true),
        ResultPanelServiceGroup(serviceName: "C", contentText: "Last")
    ]
    panel.apply(snapshot: .init(
        title: "A", subtitle: "", text: "First", statusText: "", statusSymbol: "sparkles",
        primaryActionTitle: "", secondaryActionTitle: nil, onSecondaryAction: nil, onClose: {}, serviceGroups: groups))
    func run(_ event: NSEvent) {
        _ = panel.handleKey(event, inEditor: false, hasMarkedText: false, escape: {})
    }
    let originalTarget = panel.writeTarget
    panel.pendingWrite = originalTarget
    run(try key(.downArrow, .option))
    panel.adoptServiceGroup(id: groups[2].id)
    #expect(panel.keyboard.target == nil && panel.writeTarget == originalTarget)
    panel.pendingWrite = nil
    run(try key(.downArrow, .option))
    #expect(panel.keyboard.target == .adopt(groups[2].id))
    #expect(panel.activeResultText == "First")
    run(try key(.space))
    #expect(panel.activeResultText == "Last" && panel.keyboard.target == nil)
    run(try key(.upArrow, .option))
    #expect(panel.keyboard.target == .adopt(groups[0].id))
    panel.clearContent()
    #expect(panel.keyboard == ResultKeyboardState())
}

@MainActor
@Test func resultWindowDoesNotRouteShortcutsWhenInactive() throws {
    _ = NSApplication.shared
    let window = OneclickResultWindow(contentRect: CGRect(x: 0, y: 0, width: 560, height: 220), isPinned: false)
    defer { window.close() }
    window.onKey = { _, _, _ in Issue.record("Inactive window received shortcut"); return true }
    let event = try key(.return, [.option, .command], window: window)
    #expect(!window.isKeyWindow)
    #expect(!window.performKeyEquivalent(with: event))
}

@MainActor
@Test func dockPreferenceRoundTripsAndPreservesExistingChoices() throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    #expect(fixture.defaults.string(forKey: PreferenceKeys.resultWindowActionLayout) == "followMouse")
    #expect(!fixture.defaults.bool(forKey: PreferenceKeys.resultKeyboardFirst))
    fixture.defaults.set("bottomBar", forKey: PreferenceKeys.resultWindowActionLayout)
    _ = UserDefaultsStore(defaults: fixture.defaults)
    #expect(fixture.defaults.string(forKey: PreferenceKeys.resultWindowActionLayout) == "bottomBar")
    var agent = AIAgent.defaults[0]
    let legacy = try JSONEncoder().encode(agent)
    #expect(!String(decoding: legacy, as: UTF8.self).contains("dockAction"))
    #expect(try JSONDecoder().decode(AIAgent.self, from: legacy).dockAction == .copy)
    agent.dockAction = .append
    let data = try JSONEncoder().encode(agent)
    #expect(try JSONDecoder().decode(AIAgent.self, from: data) == agent)
}

@MainActor
@Test func keyboardExampleReportsActionsLocallyAndSupportsPinning() throws {
    var events = [String]()
    let panel = ResultPanelState()
    panel.apply(snapshot: .keyboardExample(feedback: { events.append($0) }, close: { events.append("close") }))
    let space = try key(.space)
    for item in [ResultPanelState.Command.pin, .secondary, .primary, .submit] {
        #expect(panel.keyboardActions.contains(item))
        panel.keyboard.target = item
        let handled = panel.handleKey(space, inEditor: false, hasMarkedText: false, escape: {})
        #expect(handled)
    }
    #expect(panel.isPinned && panel.keyboard.editing)
    panel.inlinePromptText = "Private draft"
    panel.command(.submit)()
    panel.command(.close)()
    #expect(events == [tr("练习 · 已模拟增添，原文未变"), tr("练习 · 已模拟替换，原文未变"),
                        tr("练习 · 已模拟追问，未发送"), "close"])
    panel.clearContent()
}
