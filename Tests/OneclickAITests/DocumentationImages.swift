import AppKit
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

    func capture<V: View>(_ view: V, name: String, width: CGFloat, height: CGFloat, dark: Bool) async throws {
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
        // Illustrate a fresh installation without showing the rendering Mac's permission state.
        state.hasAccessibilityPermission = false
        state.inputMonitoringPermissionStatus = .unknown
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

    if ProcessInfo.processInfo.environment["ONECLICK_SETTINGS_ONLY"] == "1" {
        let app = KnownApplicationPreset(displayName: "TextEdit", bundleIdentifier: "com.apple.TextEdit")
        let provider = try #require(registry.services.first(where: { $0.providerKind == .openAI }))
        registry.setEnabled(true, for: provider.id)
        var translator = try #require(agents.agents.first)
        translator.useOnly([provider.id], among: registry.services.map(\.id))
        agents.update(translator)
        state.selectedApplicationSettingsBundleIdentifier = app.id
        state.selectedProviderSettingsID = provider.id
        state.agentSettingsSection = .bindings
        state.generalSection = .resultWindow
        for page in SettingsTab.allCases {
            state.selectedSettingsTab = page
            try await capture(environment(SettingsView()), name: "settings-" + page.rawValue,
                              width: 870, height: 560, dark: false)
            try await capture(environment(SettingsView()), name: "settings-" + page.rawValue + "-dark",
                              width: 1036, height: 700, dark: true)
        }
        state.selectedSettingsTab = .general
        try await capture(environment(SettingsView()), name: "settings-keyboard",
                          width: 946, height: english ? 874 : 868, dark: false)
        for section in [GeneralSettingsSection.permissions, .appearance, .workflow] {
            state.generalSection = section
            for dark in [false, true] {
                let name = "settings-" + section.rawValue + (dark ? "-dark" : "")
                try await capture(environment(SettingsView()), name: name,
                                  width: dark ? 1036 : 870, height: dark ? 700 : 560, dark: dark)
            }
        }
        state.selectedSettingsTab = .agents
        state.agentSettingsSection = .profile
        try await capture(environment(SettingsView()), name: "settings-profile", width: 870, height: 560, dark: false)
        for result in [false, true] {
            try await capture(environment(ApplicationSettingsPreview(application: app, showingResult: .constant(result))),
                              name: result ? "settings-result" : "settings-fan", width: 474, height: 414, dark: result)
        }
        state.selectedSettingsTab = .applications
        state.showingApplicationPreview = true
        for compact in [true, false] {
            let window = SettingsView()
            try await capture(environment(window), name: compact ? "settings-preview-small" : "settings-preview",
                              width: compact ? 870 : 1036, height: compact ? 560 : 700, dark: false)
        }
        state.showingApplicationPreview = false
        registry.setEnabled(false, for: provider.id)
        try await capture(environment(SettingsView()), name: "settings-unconfigured", width: 870, height: 560, dark: true)
        state.selectedSettingsTab = .workflows
        workflows.upsert(WorkflowExample.template)
        try await capture(environment(SettingsView()), name: "settings-workflow-editor", width: 870, height: 560, dark: false)
        state.selectedSettingsTab = .history
        history.isRecording = true
        var item = HistoryFixture().item(1, at: .now)
        item.applicationName = app.displayName
        item.bundleIdentifier = app.bundleIdentifier
        item.agentName = translator.name
        item.serviceName = "OpenAI"
        item.sourceText = "Share the updated prototype before Friday’s design review."
        item.outputText = "请在周五评审前分享最新原型。"
        history.add(item)
        try await capture(environment(SettingsView()), name: "settings-recorded", width: 870, height: 560, dark: false)
        state.selectedSettingsTab = .agents
        state.agentSettingsSection = .shortcuts
        try await capture(environment(SettingsView()), name: "settings-shortcuts", width: 870, height: 560, dark: false)
        registry.setEnabled(true, for: provider.id)
        let second = try #require(registry.services.first { $0.id != provider.id })
        registry.setEnabled(true, for: second.id)
        state.agentSettingsSection = .bindings
        try await capture(environment(SettingsView()), name: "settings-multiple", width: 870, height: 560, dark: false)
        try #require(fixture.backend.accessCount == 0)
        return
    }

    let menuOnly = ProcessInfo.processInfo.environment["ONECLICK_MENU_ONLY"] == "1"
    var service = AIServiceConfig.preset(kind: .openAI, priority: 0)
    service.isEnabled = true
    service.baseURL = "https://example.invalid/v1"
    let catalog = StatusCommandCatalog(agents: AIAgent.defaults, services: [service])
    let empty = StatusCommandCatalog(agents: AIAgent.defaults, services: [])
    let mode = tr("仅预览")
    for dark in [false, true] {
        let suffix = dark ? "-dark" : ""
        for setup in [false, true] {
            let fan = StatusFanView(
                commands: setup ? empty.fan : catalog.fan, highlighted: 2,
                application: "TextEdit", mode: mode, historyCount: setup ? 0 : 78,
                recording: !setup, appIcon: app.applicationIconImage,
                onHoverIndex: { _ in }, onActivate: { _ in }, onSearch: {},
                onHistory: {}, onSettings: {}, onDetails: {}
            )
            let size = StatusFanGeometry.size
            try await capture(fan, name: (setup ? "fan-setup" : "fan") + suffix,
                              width: size.width, height: size.height, dark: dark)
        }
        let size = StatusSearchView.size
        let search = StatusSearchView(state: StatusSearchState(catalog: catalog), application: "TextEdit",
                                      mode: mode, appIcon: app.applicationIconImage, activate: { _ in }, back: {})
        try await capture(search, name: "commands" + suffix, width: size.width, height: size.height, dark: dark)
    }
    if menuOnly { return }

    let previewOnly = ProcessInfo.processInfo.environment["ONECLICK_RESULT_PREVIEW"] == "1"
    let coachOnly = ProcessInfo.processInfo.environment["ONECLICK_COACH_ONLY"] == "1"
    if previewOnly || !coachOnly {
        let sample = ResultPanelState()
        var snapshot = ResultPanelModel(
            title: tr("翻译"), subtitle: "Local", providerName: "Ollama",
            agentOptions: ResultPanelAgentOption.options(for: AIAgent.defaults), selectedAgentID: AIAgent.translateID,
            text: english ? "Please send the updated proposal before the meeting. I’ll check the budget." :
                "请在会前把更新后的方案发给我，我会核对预算。",
            statusText: tr("结果"), statusSymbol: "sparkles", onAgentSelected: { _ in },
            inlinePromptPlaceholder: english ? "Refine translation…" : "继续调整翻译…", onInlinePromptSubmit: { _, _ in },
            primaryWriteMode: .replaceSelection,
            primaryActionTitle: tr("回填替换"), onPrimaryAction: { _ in }, secondaryActionTitle: tr("增添"),
            onSecondaryAction: { _ in }, onClose: {})
        sample.apply(snapshot: snapshot)
        let sides: [ResultPanelActionRailEdge] = [.leading, .trailing, .bottom, .top]
        for (index, side) in sides.enumerated() {
            sample.preferredWidth = index == 0 ? 560 : 460
            sample.setActionLayout(.followMouse, resolvedEdge: side)
            sample.keyboard.focused = index != 0
            sample.keyboard.showsHints = index == 1
            sample.keyboard.target = index == 2 ? .copy : nil
            try await capture(environment(ResultPanelView(model: sample)), name: "docked-\(index)",
                              width: sample.preferredWidth, height: sample.preferredHeight(), dark: index % 2 == 1)
        }
        snapshot.serviceGroups = [
            .init(serviceName: "Local", contentText: snapshot.text, isPrimary: true),
            .init(serviceName: "Cloud", contentText: english ? "Send me the latest plan. I’ll review the budget." :
                    "会前请把最新方案发给我，预算由我来核对。")
        ]
        sample.apply(snapshot: snapshot)
        sample.setActionLayout(.followMouse, resolvedEdge: .leading)
        sample.keyboard.target = .adopt(snapshot.serviceGroups[1].id)
        try await capture(environment(ResultPanelView(model: sample)), name: "docked-compare",
                          width: 460, height: sample.preferredHeight(), dark: false)
        sample.apply(snapshot: .keyboardExample(feedback: { _ in }, close: {}))
        sample.keyboard.target = nil
        sample.keyboard.focused = true
        sample.keyboard.showsHints = true
        sample.setActionLayout(.followMouse, resolvedEdge: .trailing)
        try await capture(environment(ResultPanelView(model: sample)), name: "keyboard-sample",
                          width: 460, height: sample.preferredHeight(), dark: true)
        try await capture(environment(GeneralResultWindowDetailView()), name: "result-settings",
                          width: 450, height: 720, dark: false)
        if previewOnly { return }
    }

    let coaches: [(String, PermissionCoachKind)] = [
        ("coach-legacy", .accessibility(modern: false)),
        ("coach-modern", .accessibility(modern: true)),
        ("coach-input", .inputMonitoring)
    ]
    for (filename, kind) in coaches {
        let card = PermissionCoachView(kind: kind, granted: false,
                                       applicationURL: URL(fileURLWithPath: "/Applications/OneclickAI.app")) {}
        let size = NSHostingView(rootView: card).fittingSize
        for dark in [false, true] {
            let name = filename + (dark ? "-dark" : "")
            try await capture(card, name: name, width: size.width, height: size.height, dark: dark)
        }
    }
    if coachOnly { return }
    let guide = FirstLaunchPermissionView(request: {}, openSettings: {}, recheck: {}, skip: {})
    try await capture(guide, name: "first-launch", width: 496, height: 257, dark: false)
    try await capture(guide, name: "first-launch-dark", width: 496, height: 257, dark: true)
    try await capture(environment(ServiceSettingsTab().padding(14)), name: "provider", width: 1020, height: 690, dark: false)
    try await capture(environment(ServiceSettingsTab().padding(12)), name: "provider-compact", width: 800, height: 470, dark: false)
    try await capture(environment(HistorySettingsTab().padding(12)), name: "history-empty", width: 800, height: 470, dark: false)
    let demo = FrontmostApplicationInfo(displayName: "TextEdit", bundleIdentifier: "com.apple.TextEdit", processIdentifier: -1)
    func menu() -> some View { environment(StatusBarMenu(currentApplication: demo)) }
    try await capture(menu(), name: "menu-empty", width: 318, height: StatusBarMenu.emptyHeight, dark: false)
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
    try await capture(menu(), name: "menu", width: 318, height: StatusBarMenu.historyHeight, dark: true)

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
        primaryWriteMode: .replaceSelection,
        primaryActionTitle: tr("回填替换"), onPrimaryAction: { _ in }, secondaryActionTitle: tr("增添"),
        onSecondaryAction: { _ in }, onClose: {}, serviceGroups: [first, second]))
    panel.preferredWidth = 566
    panel.setActionLayout(.followMouse, resolvedEdge: .trailing)
    try await capture(environment(ResultPanelView(model: panel)), name: "comparison",
                      width: panel.preferredWidth, height: panel.preferredHeight(), dark: true)

    let mapped = try #require(tester.response)
    let workflowPanel = ResultPanelState()
    workflowPanel.preferredWidth = 460
    workflowPanel.actionBarPreferredCenterXFromLeading = workflowPanel.preferredWidth / 2
    workflowPanel.apply(snapshot: .init(
        title: example.resolvedName, subtitle: example.resolvedName, providerName: tr("工作流调用"),
        text: mapped.displayText, actionText: mapped.applyText,
        statusText: tr("仅浮窗显示"), statusSymbol: "sparkles", primaryWriteMode: .replaceSelection,
        primaryActionTitle: tr("回填替换"), onPrimaryAction: { _ in },
        secondaryActionTitle: tr("增添"), onSecondaryAction: { _ in }, onClose: {}))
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

    let result = try #require(NSImage(contentsOf: folder.appendingPathComponent("comparison.png")))
    let icon = try #require(NSImage(contentsOf: root.appendingPathComponent("docs/images/app-icon.png")))
    let cover = RepositoryPreview(icon: icon, result: result, english: english)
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
    let result: NSImage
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
                    Text(english ? "AI in your menu bar" : "菜单栏里的 AI 助手")
                        .font(.system(size: 35, weight: .semibold)).foregroundStyle(mint)
                        .padding(.top, 6)
                    Text(english ? "Select text. Run an Agent.\nChoose what to write back." :
                         "选中文字，调用 Agent。\n挑选合适的结果，写回原处。")
                        .font(.system(size: 27, weight: .medium)).lineSpacing(6)
                        .foregroundStyle(.white.opacity(0.92)).padding(.top, 26)
                    Text(english ? "Mac app  ·  Offline HTML  ·  CLI  ·  Swift" : "Mac 应用  ·  离线网页  ·  命令行  ·  Swift 库")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72)).padding(.top, 32)
                }
                .fixedSize()
                Image(nsImage: result).resizable().interpolation(.high)
                    .scaledToFit()
                    .frame(width: 728)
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
