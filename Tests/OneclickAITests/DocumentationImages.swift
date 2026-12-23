import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

/// Opt-in render of the app's real SwiftUI views. Never captures the desktop,
/// opens a window on screen, uses a live provider or reads the general clipboard.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_RENDER_DOCS"] == "1"))
func renderDocumentationImages() async throws {
    let app = NSApplication.shared
    guard !["com.oneclickai.menubar", "com.oneclickai.preview"].contains(Bundle.main.bundleIdentifier ?? "") else {
        throw CocoaError(.validationMissingMandatoryProperty)
    }
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    let folder = root.appendingPathComponent(".build/screenshots")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    app.applicationIconImage = NSImage(contentsOf: root.appendingPathComponent("Build/OneclickAI.icns"))

    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    let history = HistoryStore(store: fixture.store)
    let workflows = fixture.manager()
    let state = AppState.shared

    func environment<V: View>(_ view: V) -> some View {
        view.environmentObject(state)
            .environmentObject(AIAgentManager.shared)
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
        try await Task.sleep(for: .milliseconds(400))
        host.layoutSubtreeIfNeeded()
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: frame))
        host.cacheDisplay(in: frame, to: image)
        let data = try #require(image.representation(using: .png, properties: [:]))
        let file = folder.appendingPathComponent(name + ".png")
        try data.write(to: file, options: .atomic)
        #expect(data.count > 10_000)
        window.contentView = nil
        window.close()
    }

    try await capture(environment(WorkbenchView(model: WorkbenchModel())), name: "workbench", width: 935, height: 490, dark: false)
    try await capture(environment(WorkbenchView(model: WorkbenchModel())), name: "workbench-dark", width: 935, height: 490, dark: true)
    try await capture(environment(ServiceSettingsTab().padding(14)), name: "provider", width: 1020, height: 690, dark: false)
    let longResult = String(repeating: "提案 👋 draft\n", count: 4_000)
    try await capture(LongResultView(text: longResult, monospaced: false),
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
            item.agentName = ["翻译", "润色", "翻译", "总结", "代码解释", "翻译", "润色"][n % 7]
            item.bundleIdentifier = demo.bundleIdentifier
            history.add(item)
            n += 1
        }
    }
    try await capture(menu(), name: "menu", width: 318, height: 712, dark: true)

    let panel = ResultPanelState()
    let first = ResultPanelServiceGroup(serviceName: "Local", providerName: "Ollama",
        contentText: "请在周五的设计评审前，将更新后的原型发给团队。", isPrimary: true)
    let second = ResultPanelServiceGroup(serviceName: "Cloud", providerName: "OpenAI",
        contentText: "请在周五评审之前，把最新版原型分享给各位同事。")
    panel.apply(snapshot: .init(
        title: "翻译", subtitle: "Local", providerName: "Ollama",
        agentOptions: ResultPanelAgentOption.options(for: AIAgent.defaults),
        selectedAgentID: AIAgent.translateID, text: first.contentText,
        statusText: "已完成 · 2 个结果", statusSymbol: "checkmark.circle.fill",
        onAgentSelected: { _ in }, inlinePromptPlaceholder: "继续调整翻译…", onInlinePromptSubmit: { _, _ in },
        primaryActionTitle: "回填替换", onPrimaryAction: { _ in }, secondaryActionTitle: "增添",
        onSecondaryAction: { _ in }, onClose: {}, serviceGroups: [first, second]))
    panel.preferredWidth = 566
    try await capture(environment(ResultPanelView(model: panel)), name: "comparison", width: 566, height: 262, dark: true)

    let comparison = try #require(NSImage(contentsOf: folder.appendingPathComponent("comparison.png")))
    let cover = RepositoryPreview(icon: app.applicationIconImage, comparison: comparison)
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
    let comparison: NSImage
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
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    Image(nsImage: icon).resizable().frame(width: 124, height: 124).offset(x: -12)
                    Text("OneclickAI")
                        .font(.system(size: 78, weight: .bold))
                        .foregroundStyle(.white).padding(.top, 15)
                    Text("Text tools for macOS")
                        .font(.system(size: 36, weight: .semibold)).foregroundStyle(mint)
                        .padding(.top, 5)
                    Text("Clean up text offline, compare AI\nresponses and run HTTP workflows.")
                        .font(.system(size: 25, weight: .regular)).lineSpacing(6)
                        .foregroundStyle(.white.opacity(0.85)).padding(.top, 27)
                }
                .fixedSize()
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(["Please share the updated prototype", "before Friday’s design review."], id: \.self) { line in
                            Text(line).font(.system(size: 29, weight: .medium))
                                .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Color(red: 0.10, green: 0.39, blue: 0.70))
                        }
                    }
                    .padding(.leading, 20)
                    Image(nsImage: comparison).resizable().interpolation(.high)
                        .frame(width: 610, height: 610 * 262 / 566)
                        .clipShape(RoundedRectangle(cornerRadius: 21))
                        .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.white.opacity(0.26)))
                        .shadow(color: .black.opacity(0.38), radius: 28, y: 14)
                }
            }
            .padding(.horizontal, 80)
        }
        .frame(width: 1280, height: 640)
        .clipped()
    }
}
