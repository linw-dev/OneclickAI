import AppKit
import OneclickReview
import SwiftUI
import Testing
@testable import OneclickAI

/// Opt-in render of the app's real SwiftUI views. Never captures the desktop,
/// opens a window on screen, uses a live provider or reads the general clipboard.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_RENDER_DOCS"] == "1"))
func renderDocumentationImages() async throws {
    if let language = ProcessInfo.processInfo.environment["ONECLICK_DOC_LANGUAGE"] {
        UserDefaults.standard.register(defaults: [InterfaceLanguage.preferenceKey: language])
        try #require(InterfaceLanguage.current.rawValue == language)
    }
    let app = NSApplication.shared
    guard !["com.oneclickai.menubar", "com.oneclickai.preview"].contains(Bundle.main.bundleIdentifier ?? "") else {
        throw CocoaError(.validationMissingMandatoryProperty)
    }
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    let english = InterfaceLanguage.current == .english
    let folder = root.appendingPathComponent(".build/screenshots").appendingPathComponent(InterfaceLanguage.current.rawValue)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    app.applicationIconImage = NSImage(contentsOf: root.appendingPathComponent("Build/OneclickAI.icns"))

    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    let agents = AIAgentManager(store: fixture.store)
    let history = HistoryStore(store: fixture.store)
    let workflows = fixture.manager()
    let state = AppState.shared

    func environment<V: View>(_ view: V) -> some View {
        view.environmentObject(state)
            .environmentObject(agents)
            .environmentObject(ManagedApplicationsStore.shared)
            .environmentObject(registry)
            .environmentObject(history)
            .environmentObject(HotkeyManager.shared)
            .environmentObject(AutoSelectionManager.shared)
            .environmentObject(ResultHandlingManager.shared)
            .environmentObject(workflows)
            .defaultAppStorage(fixture.defaults)
    }

    func capture<V: View>(_ view: V, name: String, width: CGFloat, height: CGFloat, dark: Bool,
                          prepare: (@MainActor (NSWindow) async throws -> Void)? = nil) async throws {
        let size = NSSize(width: width, height: height)
        let frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.close()
        }
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let content = view.frame(width: width, height: height)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.controlActiveState, .key)
        let host = NSHostingView(rootView: content)
        window.contentView = host
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(250))
        // Workbench refreshes permission status on appearance. Illustrate
        // a fresh installation without showing the rendering Mac's state.
        state.hasAccessibilityPermission = false
        state.inputMonitoringPermissionStatus = .unknown
        try await prepare?(window)
        try await Task.sleep(for: .milliseconds(150))
        host.layoutSubtreeIfNeeded()
        try #require(!window.isVisible && !state.hasAccessibilityPermission)
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: frame))
        host.cacheDisplay(in: frame, to: image)
        // Use the standard sRGB profile instead of embedding the Mac's
        // active display profile in public documentation.
        let standard = try #require(image.converting(to: .sRGB, renderingIntent: .default))
        let data = try #require(standard.representation(using: .png, properties: [:]))
        let file = folder.appendingPathComponent(name + ".png")
        try data.write(to: file, options: .atomic)
        #expect(data.count > 10_000)
    }

    for modern in [false, true] {
        let card = PermissionCoachView(modern: modern, granted: false,
                                       applicationURL: URL(fileURLWithPath: "/Applications/OneclickAI.app")) {}
        let size = NSHostingView(rootView: card).fittingSize
        for dark in [false, true] {
            let name = (modern ? "coach-modern" : "coach-legacy") + (dark ? "-dark" : "")
            try await capture(card, name: name, width: size.width, height: size.height, dark: dark)
        }
    }
    if ProcessInfo.processInfo.environment["ONECLICK_COACH_ONLY"] == "1" { return }
    let guide = FirstLaunchPermissionView(request: {}, openSettings: {}, recheck: {}, skip: {})
    try await capture(guide, name: "first-launch", width: 496, height: 257, dark: false)
    try await capture(guide, name: "first-launch-dark", width: 496, height: 257, dark: true)
    try await capture(environment(WorkbenchView(model: WorkbenchModel())), name: "workbench", width: 935, height: 490, dark: false)
    try await capture(environment(WorkbenchView(model: WorkbenchModel())), name: "workbench-dark", width: 935, height: 490, dark: true)
    let pipeline = WorkbenchModel()
    pipeline.setSteps([.cleanSpacing, .uniqueLines])
    try await capture(environment(WorkbenchView(model: pipeline)), name: "pipeline", width: 935, height: 490, dark: false)
    try await capture(environment(WorkbenchView(model: WorkbenchModel())), name: "compact", width: 790, height: 435, dark: false)
    let compare = WorkbenchModel()
    compare.select(.compare)
    let draft = compare.comparison.pair.original
    let proposal = compare.comparison.pair.revision
    let compareView = environment(WorkbenchView(model: compare))
    try await capture(compareView, name: "drafts", width: 935, height: 490, dark: false)
    try await capture(compareView, name: "drafts-dark", width: 935, height: 490, dark: true)
    try await capture(compareView, name: "drafts-compact", width: 790, height: 435, dark: false)
    compare.comparison.clear()
    try await capture(compareView, name: "drafts-empty", width: 790, height: 435, dark: true)
    compare.comparison.edit(String(repeating: "Example 🌿\n", count: 14_000), side: .original)
    try await capture(compareView, name: "drafts-large", width: 790, height: 435, dark: false)
    // Use the same controls as a reader following the walkthrough. These
    // in-memory events go only to the hidden sheet, never to the system.
    @MainActor func press(_ window: NSWindow, _ code: UInt16, _ characters: String,
                          _ flags: NSEvent.ModifierFlags) async throws {
        let key = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)
        let event = try #require(key)
        try #require(window.performKeyEquivalent(with: event))
        try await Task.sleep(for: .milliseconds(125))
    }

    @MainActor func textViews(in view: NSView) -> [NSTextView] {
        if let text = view as? NSTextView { return [text] }
        return view.subviews.flatMap { textViews(in: $0) }
    }

    let edits = try await DraftReview.compare(draft, proposal)
    let sampleReview = try #require(edits)
    let time = try #require(sampleReview.edits.first { $0.original == "15:00" && $0.proposed == "16:00" })
    let expected = proposal.replacingOccurrences(of: "16:00", with: "15:00")
    try #require(sampleReview.edits.count == (english ? 3 : 2))
    try #require(sampleReview.edits.filter { !$0.details.isEmpty }.map(\.id) == [time.id])
    try #require(sampleReview.preview(rejecting: [time.id]).text.utf8.elementsEqual(expected.utf8))
    for (name, dark) in [("review", true), ("review", false), ("final", true), ("final", false)] {
        let sheet = DraftReviewSheet(input: draft, result: proposal, monospaced: false,
                                     workbenchInput: compare.input) { _ in }
        try await capture(sheet, name: dark ? name + "-dark" : name, width: 752, height: 448, dark: dark) { window in
            for _ in 0..<time.id { try await press(window, 125, "\u{F701}", [.command, .option, .function, .numericPad]) }
            try await press(window, 40, "k", .command)
            let root = try #require(window.contentView)
            let reviewed = textViews(in: root)
            try #require(reviewed.contains { !$0.isEditable && $0.string.utf8.elementsEqual(expected.utf8) })
            guard name == "final" else { return }

            try await press(window, 14, "e", [.command, .shift])
            let panes = textViews(in: root)
            let writer = try #require(panes.first { $0.isEditable })
            let reader = try #require(panes.first { !$0.isEditable })
            try #require(writer.string.utf8.elementsEqual(expected.utf8))
            let note = english ? "Please bring your latest sketches." : "请带上最新的草图。"
            let end = NSRange(location: expected.utf16.count, length: 0)
            writer.insertText("\n\n" + note, replacementRange: end)
            writer.breakUndoCoalescing()
            try await Task.sleep(for: .milliseconds(120))
            try #require(writer.string.utf8.elementsEqual((expected + "\n\n" + note).utf8))
            try #require(reader.string.utf8.elementsEqual(proposal.utf8))
            writer.setSelectedRange(NSRange(location: end.location + 2, length: note.utf16.count))
        }
    }
    // Match the public demo. Uncheck the 09:00 proposal, then locate
    // the next warning without changing any of the three decisions.
    let tasks = english ? ["Lights", "Sound", "Seating"] : ["灯光", "音响", "座位"]
    func schedule(_ order: [Int]) -> String {
        zip(["09:00", "10:00", "11:00"], order).map { $0 + " " + tasks[$1] }.joined(separator: "\n")
    }
    let original = schedule([0, 1, 2]), revision = schedule([2, 0, 1])
    let rotated = try await DraftReview.compare(original, revision)
    let checked = try #require(rotated)
    let issues = checked.taskMoves.compactMap { $0.conflict(rejecting: [0]) }
    try #require(issues == [.duplicate, .missing])
    let mixed = schedule([0, 0, 1])
    try #require(checked.preview(rejecting: [0]).text == mixed)
    for dark in [false, true] {
        let sheet = DraftReviewSheet(input: original, result: revision, monospaced: false) { _ in }
        try await capture(sheet, name: dark ? "tasks-dark" : "tasks", width: 752, height: 448, dark: dark) { window in
            try await press(window, 40, "k", .command)
            try await press(window, 38, "j", [.command, .option])
            let root = try #require(window.contentView)
            try #require(textViews(in: root).contains { !$0.isEditable && $0.string == mixed })
        }
    }
    let many = DraftReviewSheet(input: String(repeating: "15:00 start\n", count: DraftReview.groupLimit),
                                result: String(repeating: "16:00 start\n", count: DraftReview.groupLimit),
                                monospaced: false) { _ in }
    try await capture(many, name: "review-many", width: 752, height: 448, dark: false)
    let common = String(repeating: "reference/", count: 7)
    let links = try await DraftReview.compare("https://example.invalid/\(common)original?time=15",
                                              "https://example.invalid/\(common)revision?time=16")
    let detail = try #require(links?.edits.first)
    try await capture(ReviewDetailView(edit: detail, monospaced: false),
                      name: "review-detail", width: 448, height: 306, dark: true)
    let invalid = WorkbenchModel()
    invalid.select(.formatJSON)
    invalid.edit("{\n  \"items\": [1,2,]\n}")
    try await capture(environment(WorkbenchView(model: invalid)), name: "json-error", width: 790, height: 435, dark: false)
    try await capture(environment(ServiceSettingsTab().padding(14)), name: "provider", width: 1020, height: 690, dark: false)
    try await capture(environment(ServiceSettingsTab().padding(12)), name: "provider-compact", width: 800, height: 470, dark: false)
    let device = WorkbenchModel()
    device.select(WorkbenchModel.Mode.onDevice)
    try await capture(environment(WorkbenchView(model: device)), name: "device", width: 790, height: 435, dark: true)
    let external = WorkbenchModel()
    external.select(WorkbenchModel.Mode.agent)
    try await capture(environment(WorkbenchView(model: external)), name: "no-providers", width: 790, height: 435, dark: false)
    try await capture(environment(HistorySettingsTab().padding(12)), name: "history-empty", width: 800, height: 470, dark: false)
    let longResult = String(repeating: "提案 👋 draft\n", count: 4_000)
    try await capture(NativeTextPane(text: longResult, monospaced: false),
                      name: "long-result", width: 420, height: 270, dark: true)

    let demo = FrontmostApplicationInfo(displayName: "TextEdit", bundleIdentifier: "com.apple.TextEdit", processIdentifier: -1)
    func menu() -> some View { environment(StatusBarMenu(currentApplication: demo)) }
    try await capture(menu(), name: "menu-empty", width: 318, height: 390, dark: false)
    registry.setEnabled(true, for: registry.services[0].id)
    registry.setEnabled(true, for: registry.services[1].id)
    history.isRecording = true
    let calendar = Calendar.current
    let start = calendar.startOfDay(for: Date())
    let samples = HistoryFixture()
    var n = 0
    for (day, uses) in [5, 10, 7, 16, 10, 13, 17].enumerated() {
        let date = try #require(calendar.date(byAdding: .day, value: day - 6, to: start))
        for _ in 0..<uses {
            var item = samples.item(n, at: date)
            item.agentName = AIAgent.defaults[[0, 1, 0, 2, 3, 0, 1][n % 7]].name
            item.bundleIdentifier = demo.bundleIdentifier
            history.add(item)
            n += 1
        }
    }
    try await capture(menu(), name: "menu", width: 318, height: 712, dark: true)

    try await capture(environment(AgentManagementTab().padding(12)), name: "agents", width: 800, height: 470, dark: false)
    var latest = samples.item(n, at: start.addingTimeInterval(9 * 3600))
    latest.applicationName = demo.displayName
    latest.bundleIdentifier = demo.bundleIdentifier
    latest.agentName = AIAgent.defaults[0].name
    latest.serviceName = "Ollama"
    latest.autoApplied = false
    latest.sourceText = english ? "请在周五评审前，把更新后的原型分享给团队。" : "Share the updated prototype before Friday’s design review."
    latest.outputText = english ? "Share the updated prototype before Friday’s design review." : "请在周五评审前，把更新后的原型分享给团队。"
    history.add(latest)
    try await capture(environment(HistorySettingsTab().padding(12)), name: "history", width: 800, height: 470, dark: true)
    try await capture(environment(WorkbenchView(model: external)), name: "provider-mode", width: 790, height: 435, dark: false)
    workflows.upsert(CustomWorkflow(name: english ? "Review a draft" : "评审草稿",
                                   endpointURL: "https://example.invalid/review",
                                   responseDisplayPath: "summary", responseApplyPath: "text"))
    try await capture(environment(CustomWorkflowSettingsTab().padding(12)), name: "workflow", width: 800, height: 470, dark: false)

    let example = WorkflowExample.template
    let tester = WorkflowTestModel()
    tester.input = WorkflowExample.input
    tester.sample = WorkflowExample.json
    tester.start(CustomWorkflowService(workflow: example, vault: fixture.vault))
    while tester.isRunning { try await Task.sleep(for: .milliseconds(5)) }
    try #require(tester.response != nil && fixture.backend.accessCount == 0)
    let section = WorkflowTestView(workflow: .constant(example), model: tester).padding(12)
    try await capture(section, name: "mapping", width: 670, height: 602, dark: false)
    try await capture(WorkflowExampleView(create: { _ in }), name: "workflow-empty", width: 448, height: 460, dark: false)
    var nested = example
    nested.responseDisplayPath = "records[0].translations[0].message.content"
    let longFields = WorkflowTestModel()
    longFields.sample = #"{"records":[{"translations":[{"message":{"content":"sample"}}]}]}"#
    let compact = WorkflowTestView(workflow: .constant(nested), model: longFields).padding(10)
    try await capture(compact, name: "workflow-fields", width: 435, height: 460, dark: false)

    let panel = ResultPanelState()
    let first = ResultPanelServiceGroup(serviceName: "Local", providerName: "Ollama",
        contentText: english ? "Share the new prototype before Friday’s design review." :
            "请在周五的设计评审前，将更新后的原型发给团队。", isPrimary: true)
    let second = ResultPanelServiceGroup(serviceName: "Cloud", providerName: "OpenAI",
        contentText: english ? "Please send the latest prototype before Friday’s review." :
            "请在周五评审之前，把最新版原型分享给各位同事。")
    panel.apply(snapshot: .init(
        title: tr("翻译"), subtitle: "Local", providerName: "Ollama",
        agentOptions: ResultPanelAgentOption.options(for: AIAgent.defaults),
        selectedAgentID: AIAgent.translateID, text: first.contentText,
        statusText: english ? "Done · 2 results" : "已完成 · 2 个结果", statusSymbol: "checkmark.circle.fill",
        onAgentSelected: { _ in }, inlinePromptPlaceholder: english ? "Refine the translation…" : "继续调整翻译…", onInlinePromptSubmit: { _, _ in },
        primaryActionTitle: tr("回填替换"), onPrimaryAction: { _ in }, secondaryActionTitle: tr("增添"),
        onSecondaryAction: { _ in }, onCompare: { _ in }, onClose: {}, serviceGroups: [first, second]))
    panel.preferredWidth = 566
    panel.actionBarPreferredCenterXFromLeading = panel.preferredWidth / 2
    try await capture(environment(ResultPanelView(model: panel)), name: "comparison", width: 566, height: 262, dark: true)

    let mapped = try #require(tester.response)
    let workflowPanel = ResultPanelState()
    workflowPanel.preferredWidth = 460
    workflowPanel.actionBarPreferredCenterXFromLeading = workflowPanel.preferredWidth / 2
    workflowPanel.apply(snapshot: .init(
        title: example.resolvedName, subtitle: example.resolvedName, providerName: tr("工作流调用"),
        text: mapped.displayText, actionText: mapped.applyText,
        statusText: tr("仅浮窗显示"), statusSymbol: "sparkles",
        primaryActionTitle: tr("回填替换"), onPrimaryAction: { _ in },
        secondaryActionTitle: tr("增添"), onSecondaryAction: { _ in }, onCompare: { _ in }, onClose: {}))
    try #require(workflowPanel.previewField == .display)
    try await capture(environment(ResultPanelView(model: workflowPanel)), name: "workflow-display",
                      width: 460, height: workflowPanel.preferredHeight(), dark: false)
    workflowPanel.preview(.writeBack)
    try await capture(environment(ResultPanelView(model: workflowPanel)), name: "workflow-write",
                      width: 460, height: workflowPanel.preferredHeight(), dark: true)
    workflowPanel.setActionLayout(.leadingRail)
    try await capture(environment(ResultPanelView(model: workflowPanel)), name: "workflow-rail",
                      width: 460, height: workflowPanel.preferredHeight(), dark: false)
    workflowPanel.setActionLayout(.followMouse, resolvedEdge: .trailing)
    workflowPanel.primaryActionTitle = tr("增添到原文后")
    workflowPanel.secondaryActionTitle = tr("回填替换")
    workflowPanel.reportWriteBack(.unconfirmed)
    try await capture(environment(ResultPanelView(model: workflowPanel)), name: "workflow-trailing",
                      width: 460, height: workflowPanel.preferredHeight(), dark: true)
    panel.preferredWidth = 460
    panel.setActionLayout(.leadingRail)
    panel.reportWriteBack(.notSent)
    try await capture(environment(ResultPanelView(model: panel)), name: "comparison-column",
                      width: 460, height: panel.preferredHeight(), dark: false)
    panel.reportWriteBack(.confirmed)
    panel.agentOptions = (0..<20).map { .init(id: UUID(), name: "Agent \($0)") } + [
        .init(id: AIAgent.translateID, name: english ? "Translate the product newsletter into English" : "把每周产品更新邮件翻译为简体中文")
    ]
    try await capture(environment(ResultPanelView(model: panel)), name: "comparison-many",
                      width: 460, height: panel.preferredHeight(), dark: true)

    let review = try #require(NSImage(contentsOf: folder.appendingPathComponent("review-dark.png")))
    let icon = try #require(NSImage(contentsOf: root.appendingPathComponent("docs/images/app-icon.png")))
    let cover = RepositoryPreview(icon: icon, review: review, english: english)
    let renderer = ImageRenderer(content: cover)
    renderer.isOpaque = true
    let image = try #require(renderer.cgImage)
    #expect(image.width == 1280 && image.height == 640)
    let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    #expect(png.count < 1_000_000)
    try png.write(to: folder.appendingPathComponent("social-preview.png"), options: .atomic)
}

/// Fixed pixel dimensions keep the repository artwork independent of the display scale.
private struct RepositoryPreview: View {
    let icon: NSImage
    let review: NSImage
    let english: Bool
    private let mint = Color(red: 0.43, green: 0.95, blue: 0.85)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.035, green: 0.08, blue: 0.16),
                                    Color(red: 0.065, green: 0.18, blue: 0.29)],
                           startPoint: .bottomLeading, endPoint: .topTrailing)
            RadialGradient(colors: [mint.opacity(0.38), mint.opacity(0)],
                           center: UnitPoint(x: 0.82, y: 0.46), startRadius: 0, endRadius: 560)
            ForEach(0..<12, id: \.self) { i in
                Ellipse()
                    .stroke(mint.opacity(0.13), lineWidth: 1)
                    .frame(width: 900, height: 480 + CGFloat(i * 34))
                    .rotationEffect(.degrees(-34))
                    .offset(x: 455 + CGFloat(i * 9), y: 110)
            }
            HStack(spacing: 34) {
                VStack(alignment: .leading, spacing: 0) {
                    Image(nsImage: icon).resizable().interpolation(.high).frame(width: 108, height: 108).offset(x: -10)
                    Text("OneclickAI")
                        .font(.system(size: 74, weight: .bold))
                        .foregroundStyle(.white).padding(.top, 12)
                    Text(english ? "Review drafts offline" : "离线对比，逐处审阅")
                        .font(.system(size: 35, weight: .semibold)).foregroundStyle(mint)
                        .padding(.top, 6)
                    Text(english ? "Accept the new wording.\nKeep the meeting at 15:00." :
                         "采用更自然的措辞，\n会议仍在 15:00 开始。")
                        .font(.system(size: 27, weight: .medium)).lineSpacing(6)
                        .foregroundStyle(.white.opacity(0.92)).padding(.top, 26)
                    Text(english ? "HTML file  ·  Mac app  ·  CLI  ·  Swift" : "离线网页  ·  Mac 应用  ·  命令行  ·  Swift 库")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72)).padding(.top, 32)
                }
                .fixedSize()
                Image(nsImage: review).resizable().interpolation(.high)
                    .frame(width: 752, height: 448)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.25)))
                    .shadow(color: .black.opacity(0.4), radius: 34, y: 18)
            }
            .padding(.horizontal, 58)
        }
        .frame(width: 1280, height: 640)
        .clipped()
    }
}
