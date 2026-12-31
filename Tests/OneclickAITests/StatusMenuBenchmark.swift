import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

/// Repeated opens, including root construction, layout and drawing into a bitmap at
/// each menu's actual size. Excludes mouse dispatch, permission checks and onscreen
/// presentation. Each opening builds a fresh list or details host as in the app.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_MENU_BENCHMARK"] == "1"))
func benchmarkStatusMenu() async throws {
    try #require(!(Bundle.main.bundleIdentifier ?? "").hasPrefix("com.oneclickai."))
    let app = NSApplication.shared
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    let workflows = fixture.manager()
    let agents = AIAgentManager(store: fixture.store)
    try #require(agents.agents.count == 4)
    let service = try #require(registry.services.first)
    registry.setEnabled(true, for: service.id)

    // Change the target on every pair and check that both menus redraw.
    let targets = [
        FrontmostApplicationInfo(displayName: "TextEdit", bundleIdentifier: "test.textedit", processIdentifier: -1),
        FrontmostApplicationInfo(displayName: "Notes", bundleIdentifier: "test.notes", processIdentifier: -1)
    ]
    let sample = HistoryFixture()
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: Date())
    let records = try (0..<78).map { index in
        let target = targets[index % targets.count]
        let date = try #require(calendar.date(byAdding: .day, value: -(index * 7 / 78), to: today))
        var item = sample.item(index, at: date)
        item.applicationName = target.displayName
        item.bundleIdentifier = target.bundleIdentifier
        item.agentName = agents.agents[index % agents.agents.count].name
        return item
    }
    fixture.store.saveCodable(records, forKey: PreferenceKeys.historyRecords)
    let history = HistoryStore(store: fixture.store)
    history.isRecording = true
    try #require(history.statistics(for: .days7).total.invocations == records.count)

    func makeWindow(size: CGSize) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        return window
    }
    func catalog(for target: FrontmostApplicationInfo) -> StatusCommandCatalog {
        let selected = StatusCommandCatalog.menuAgent(for: target, agents: agents.agents, hotkeys: .shared)
        return StatusCommandCatalog(agents: agents.agents, services: registry.enabledServices,
                                    workflows: workflows.workflows, selectedAgentID: selected?.id)
    }
    let listSize = StatusSearchView.size(for: catalog(for: targets[0]))
    for target in targets {
        let commands = catalog(for: target)
        try #require(commands.visibleActions.first?.id == .agent(agents.agents[0].id))
        try #require(StatusSearchView.size(for: commands) == listSize)
    }
    let detailsSize = StatusBarMenu.menuSize(hasHistory: true)
    let detailsWindow = makeWindow(size: detailsSize)
    let listWindow = makeWindow(size: listSize)
    defer {
        detailsWindow.close()
        listWindow.close()
    }
    let icon: NSImage = app.applicationIconImage

    func measure(_ target: FrontmostApplicationInfo, actionList: Bool) throws -> (Double, NSBitmapImageRep) {
        let window = actionList ? listWindow : detailsWindow
        defer {
            if actionList { window.contentView = nil }
            else { window.contentViewController = nil }
        }
        let start = DispatchTime.now().uptimeNanoseconds
        if actionList {
            let commands = catalog(for: target)
            let mode = ResultHandlingManager.shared.mode(for: target)
            let root = StatusSearchView(
                state: StatusSearchState(catalog: commands), application: target.displayName,
                mode: mode == .showFloatingPanel ? tr("仅预览") : mode.displayName,
                appIcon: icon, activate: { _ in }, showsUpdateReminder: true
            )
            .defaultAppStorage(fixture.defaults)
            let host = NSHostingView(rootView: root)
            host.sizingOptions = []
            window.contentView = host
            window.setContentSize(StatusSearchView.size(for: commands))
        } else {
            let root = StatusBarMenu(currentApplication: target)
                .environmentObject(AppState.shared)
                .environmentObject(agents)
                .environmentObject(ManagedApplicationsStore.shared)
                .environmentObject(registry)
                .environmentObject(history)
                .environmentObject(HotkeyManager.shared)
                .environmentObject(AutoSelectionManager.shared)
                .environmentObject(ResultHandlingManager.shared)
                .environmentObject(workflows)
                .defaultAppStorage(fixture.defaults)
            window.contentViewController = NSHostingController(rootView: root)
            window.setContentSize(detailsSize)
        }
        guard let view = window.contentView else { throw CocoaError(.coderInvalidValue) }
        view.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw CocoaError(.coderInvalidValue)
        }
        view.cacheDisplay(in: view.bounds, to: image)
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        try #require(!window.isVisible && image.pixelsWide > 0 && image.pixelsHigh > 0)
        return (elapsed, image)
    }

    var samples = [[Double](), [Double]()]
    var firstFrame = [Data?](repeating: nil, count: 2)
    let warmups = 4, pairs = 40
    for i in 0..<(warmups + pairs) {
        // Balance order independently of which application is active.
        let order = (i / 2).isMultiple(of: 2) ? [0, 1] : [1, 0]
        for variant in order {
            try autoreleasepool {
                let (time, image) = try measure(targets[i % targets.count], actionList: variant == 1)
                if i >= warmups {
                    samples[variant].append(time)
                    if i == warmups || i == warmups + 1 {
                        let png = try #require(image.representation(using: .png, properties: [:]))
                        if i == warmups { firstFrame[variant] = png }
                        else { try #require(firstFrame[variant] != png, "Offscreen menu did not update") }
                    }
                }
            }
            await Task.yield()
        }
    }
    try #require(fixture.backend.accessCount == 0)
    print("Menu offscreen layout + bitmap, \(pairs) pairs, \(warmups) warmups, 78 records, 4 Agents, " +
          "\(InterfaceLanguage.current.rawValue). Excludes input, permissions and presentation.")
    for (index, name) in ["Right-click details", "Action list"].enumerated() {
        let values = samples[index].sorted()
        let size = index == 0 ? detailsSize : listSize
        let median = (values[pairs / 2 - 1] + values[pairs / 2]) / 2
        let p95 = values[Int(ceil(Double(pairs) * 0.95)) - 1]
        print("\(name) \(Int(size.width))×\(Int(size.height)) pt " +
              String(format: "| median %.3f ms | p95 %.3f ms", median, p95))
    }
}
