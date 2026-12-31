import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

private func paletteItems(english: Bool = false) -> [ActionPaletteItem] {
    let id = UUID()
    return [
        .init(target: .agent(id), title: english ? "Translate" : "翻译成中文", symbol: "character.bubble", keywords: "translate fanyi",
              destination: "OpenAI · gpt-5.4-mini", output: english ? "Preview only" : "仅浮窗显示"),
        .init(target: .agent(UUID()), title: english ? "Polish" : "润色", symbol: "pencil", keywords: "polish",
              destination: "OpenAI · gpt-5.4-mini", output: english ? "Replace" : "替换选区"),
        .init(target: .agent(UUID()), title: english ? "Summarize" : "总结", symbol: "text.alignleft", keywords: "summarize",
              destination: "DeepSeek", output: english ? "Preview only" : "仅浮窗显示"),
        .init(target: .agent(UUID()), title: english ? "Explain code" : "代码解释", symbol: "chevron.left.forwardslash.chevron.right", keywords: "code",
              destination: "OpenAI · gpt-5.4-mini", output: english ? "Append" : "增添到原文后"),
        .init(target: .workflow(id), title: english ? "Look up ticket" : "查询工单", symbol: "arrow.triangle.branch", keywords: "lookup",
              destination: "issues.example.com", output: english ? "Preview only" : "仅浮窗显示"),
        .init(target: .workflow(UUID()), title: english ? "Save to notes" : "收藏到知识库", symbol: "arrow.triangle.branch", keywords: "save",
              destination: "notes.example.com", output: english ? "Preview only" : "仅浮窗显示")
    ]
}

@Test func actionPaletteSearchKeepsTargetsDistinctAndNeverIndexesDestination() {
    let items = paletteItems()
    let all = ActionPaletteItem.matching(items, query: "  ", aiOnly: false)
    #expect(Set(all.map(\.id)).count == items.count)
    #expect(ActionPaletteItem.matching(items, query: "AI  fanyi", aiOnly: false).map(\.id) == [items[0].id])
    #expect(ActionPaletteItem.matching(items, query: "工单 http", aiOnly: false).map(\.id) == [items[4].id])
    #expect(ActionPaletteItem.matching(items, query: "issues", aiOnly: false).isEmpty)
    #expect(ActionPaletteItem.matching(items, query: "http", aiOnly: true).isEmpty)
    #expect(ActionPaletteItem.matching(items, query: "", aiOnly: true).count == 4)
}

@Test func actionPaletteNeverFallsBackToSelectionOrTheStoredInstruction() throws {
    let items = paletteItems()
    func build(_ index: Int, _ manual: Bool, _ draft: String, _ note: String?) -> ActionPaletteRequest? {
        ActionPaletteRequest(item: items[index], manual: manual, draft: draft, instruction: note)
    }
    #expect(build(0, true, "\n ", nil) == nil)
    #expect(build(0, false, "", " ") == nil)
    #expect(build(4, true, "text", "private") == nil)
    let request = try #require(build(0, true, "  if a_b {\r\n  } ", " short "))
    #expect(request.input == "  if a_b {\r\n  } ")
    #expect(request.instruction == "short")
    let selection = try #require(build(4, false, "unsent pasted text", nil))
    #expect(selection.input == nil && selection.instruction == nil)
}

@Test func actionPaletteKeysDoNotInterceptCompositionAndMultilineEditing() {
    func key(_ code: UInt16, _ text: String, cmd: Bool = false, composing: Bool = false,
             draft: Bool = false, repeatKey: Bool = false) -> ActionPaletteKey? {
        .resolve(code: code, text: text, flags: cmd ? .command : [], composing: composing,
                 editingDraft: draft, repeating: repeatKey)
    }
    #expect(key(53, "\u{1b}", composing: true) == nil)
    #expect(key(36, "\r", composing: true) == nil)
    #expect(key(36, "\r", draft: true) == nil)
    #expect(key(125, "\u{f701}", draft: true) == nil)
    #expect(key(36, "\r", cmd: true, draft: true) == .run)
    #expect(key(36, "\r", repeatKey: true) == nil)
    #expect(key(125, "\u{f701}", repeatKey: true) == .move(1))
    #expect(key(9, "v", cmd: true) == nil)
    #expect(key(17, "t", cmd: true) == .toggleManual)
    #expect(key(34, "i", cmd: true) == .toggleInstruction)
    #expect(key(3, "f", cmd: true) == .search)
    #expect(key(25, "9", cmd: true) == .number(8))
    #expect(key(25, "9", cmd: true, repeatKey: true) == nil)
}

@Test func actionPaletteFitsConstrainedAndOffsetDisplays() {
    let display = CGRect(x: -1080, y: 24, width: 1080, height: 790)
    let compact = CGRect(x: 1500, y: -450, width: 495, height: 410)
    for visible in [display, compact] {
        for pointer in [visible.origin, CGPoint(x: visible.maxX, y: visible.maxY),
                        CGPoint(x: visible.midX, y: visible.midY)] {
            for count in [0, 3, 6, 30] {
                let frame = ActionPaletteLayout.frame(pointer: pointer, visible: visible, count: count,
                                                      manual: true, instruction: true)
                #expect(visible.contains(frame))
                #expect(frame.width > 0 && frame.height > 0)
            }
        }
    }
}

@MainActor
@Test func actionPaletteSearchKeepsAIChoiceAndResetsUnmatchedSelections() {
    let items = paletteItems()
    let state = ActionPaletteState(application: "TextEdit", items: items, manual: false)
    state.move(-1)
    #expect(state.current?.id == items.last?.id)
    state.filter("http")
    #expect(state.current?.id == items[4].id)
    state.toggleInstruction()
    #expect(state.current?.id == items.first?.id)
    state.move(2)
    state.toggleInstruction()
    #expect(state.current?.id == items[2].id)
    state.filter("no matches")
    state.move(-1)
    #expect(state.current == nil)
}

@MainActor
@Test func actionPaletteManualFallbackRestoresChosenActionAndOneTimeInstructions() {
    let items = paletteItems()
    let state = ActionPaletteState(application: "TextEdit", items: items, manual: true,
                                   preferred: items[2].id, instruction: "Keep it short")
    #expect(state.current?.id == items[2].id)
    #expect(state.manual && state.addingInstruction && state.hasInstruction)
    #expect(state.instruction.stringValue == "Keep it short")
    let workflow = ActionPaletteState(application: "", items: items, manual: false,
                                      preferred: items[4].id, instruction: "Never sent", allowsSelection: false)
    #expect(workflow.manual && workflow.current?.id == items[4].id)
    #expect(!workflow.addingInstruction && workflow.instruction.stringValue.isEmpty)
}

/// Off-screen SwiftUI chrome using fixture labels only. No selected text, no requests.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_PALETTE_SCREENSHOT"] != nil))
func actionPaletteSnapshot() async throws {
    let env = ProcessInfo.processInfo.environment
    let path = try #require(env["ONECLICK_PALETTE_SCREENSHOT"])
    let folder = URL(fileURLWithPath: path, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    UserDefaults.standard.register(defaults: [InterfaceLanguage.preferenceKey: env["ONECLICK_DOC_LANGUAGE"] ?? "zh-Hans"])
    _ = NSApplication.shared
    let items = paletteItems(english: InterfaceLanguage.current == .english)
    for manual in [false, true] {
        let state = ActionPaletteState(application: "TextEdit", items: items, manual: manual)
        if manual { state.draft = "See you at the design review.\nPlease send your notes by Friday." }
        let size = ActionPaletteLayout.frame(pointer: .zero, visible: CGRect(x: 0, y: 0, width: 1000, height: 900),
                                             count: state.items.count, manual: manual, instruction: false).size
        let rect = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }
        window.appearance = NSAppearance(named: manual ? .darkAqua : .aqua)
        let content = ActionPaletteView(state: state, perform: { _ in }, choose: { _ in })
            .frame(width: size.width, height: size.height)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, manual ? .dark : .light)
            .environment(\.controlActiveState, .key)
        let host = NSHostingView(rootView: content)
        window.contentView = host
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        host.layoutSubtreeIfNeeded()
        try #require(!window.isVisible)
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: rect))
        host.cacheDisplay(in: rect, to: image)
        let standard = try #require(image.converting(to: .sRGB, renderingIntent: .default))
        let data = try #require(standard.representation(using: .png, properties: [:]))
        try data.write(to: folder.appendingPathComponent(manual ? "palette-manual.png" : "palette.png"), options: .atomic)
        #expect(data.count > 10_000)
    }
}

/// Only local events delivered to the owned panel. Never synthesizes input
/// into the foreground application and never calls a configured service.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_MENU_WINDOW"] == "1"))
func actionPaletteNativeWindow() async throws {
    _ = NSApplication.shared
    let controller = ActionPaletteController()
    var shown: [Bool] = []
    controller.onPresentationChange = { shown.append($0) }
    defer { controller.dismiss() }
    let items = paletteItems()
    var selections: [ExecutionTriggerTarget] = []
    var drafts: [String?] = []
    var notes: [String?] = []
    func open() async throws -> NSWindow {
        controller.present(application: "Fixture", items: items, manual: false, onRun: {
            selections.append($0)
            drafts.append($1)
            notes.append($2)
        }, onSettings: { Issue.record("Unexpected settings") })
        try await waitForAppState { NSApp.windows.contains { $0.title == tr("动作面板") && $0.isKeyWindow } }
        let window = try #require(NSApp.windows.first { $0.title == tr("动作面板") && $0.isKeyWindow })
        try await waitForAppState { window.firstResponder is NSTextView }
        try await Task.sleep(for: .milliseconds(140))
        return window
    }
    func press(_ panel: NSWindow, _ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags = []) throws {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
            context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code))
        panel.sendEvent(event)
    }
    let panel = try await open()
    let toggle = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.control, .shift],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
        characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
    let shortcut = ActionPaletteShortcutBinding.suggested
    #expect(HotkeyManager.matchesLocalPaletteKey(toggle, binding: .init(shortcut)))
    #expect(!HotkeyManager.matchesLocalPaletteKey(toggle, binding: .init(shortcut, assigned: [shortcut])))
    #expect(!HotkeyManager.matchesLocalPaletteKey(toggle, binding: .init()))
    try press(panel, 125, "\u{f701}")
    try press(panel, 36, "\r")
    #expect(selections == [items[1].target] && !controller.isVisible && drafts == [nil])
    let second = try await open()
    try press(second, 17, "t", .command)
    try await waitForAppState { (second.firstResponder as? NSTextView)?.isFieldEditor == false }
    try press(second, 36, "\r", .command)
    #expect(controller.isVisible && selections.count == 1)
    let editor = try #require(second.firstResponder as? NSTextView)
    editor.insertText("Sample\nline two", replacementRange: editor.selectedRange())
    try await Task.sleep(for: .milliseconds(100))
    try press(second, 36, "\r", .command)
    #expect(selections == [items[1].target, items[0].target])
    #expect(drafts == [nil, "Sample\nline two"] && !controller.isVisible)
    let third = try await open()
    try press(third, 34, "i", .command)
    try await Task.sleep(for: .milliseconds(140))
    let instruction = try #require(third.firstResponder as? NSTextView)
    instruction.insertText("Brief", replacementRange: instruction.selectedRange())
    try press(third, 36, "\r")
    #expect(notes == [nil, nil, "Brief"] && !controller.isVisible)
    let last = try await open()
    try press(last, 53, "\u{1b}")
    #expect(selections.count == 3 && !controller.isVisible)
    #expect(shown == [true, false, true, false, true, false, true, false])
}

@MainActor
@Test func actionPaletteRevealsHiddenRecipientsBeforeExecution() throws {
    let items = paletteItems()
    let state = ActionPaletteState(application: "Test", items: items, manual: true)
    state.visibleRows = [items[0].id]
    #expect(state.visibleTarget(at: 4) == nil)
    #expect(state.revealRequest == 1 && state.current?.id == items[4].id)
    state.visibleRows = [items[4].id]
    let item = try #require(state.visibleTarget(at: state.selection))
    #expect(ActionPaletteRequest(item: item, manual: true, draft: "", instruction: nil) == nil)
    state.draft = "DEV-2048"
    let chosen = try #require(state.visibleTarget(at: state.selection))
    #expect(ActionPaletteRequest(item: chosen, manual: true, draft: state.draft, instruction: nil)?.target == items[4].target)
    // Filter the table without changing the selected index. The row occupying
    // index zero must not inherit permission from a previously visible item.
    state.filter("code")
    #expect(state.visibleTarget(at: 0) == nil)
    #expect(state.revealRequest == 2)
}
