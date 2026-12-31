import AppKit
import SwiftUI

/// A nonactivating panel keeps the original editor frontmost while allowing
/// the system field editor to handle marked text and input methods normally.
@MainActor
final class StatusLauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    struct Context {
        let catalog: StatusCommandCatalog
        let application: String
        let mode: String
        let historyCount: Int
        let recording: Bool
        let buttonFrame: CGRect
        let visibleFrame: CGRect
    }

    private var context: Context?
    private var fan: NSHostingView<StatusFanView>?
    private var search: StatusSearchState?
    var visibleActionCount: Int { search?.visibleRows.count ?? 0 }
    private var highlight: Int?
    private var searchFromFan = false
    private var press: StatusItemPress?
    private var outsideClick: Any?
    var onAction: ((StatusCommand.ID, Bool) -> Void)?
    var onDismiss: (() -> Void)?

    init() {
        super.init(contentRect: CGRect(origin: .zero, size: StatusFanGeometry.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isRestorable = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        level = .popUpMenu
        title = "OneclickAI"
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        animationBehavior = .none
        acceptsMouseMovedEvents = true
    }

    func present(_ snapshot: Context, pressOrigin: CGPoint?) {
        context = snapshot
        press = pressOrigin.map { StatusItemPress(origin: $0) }
        // Avoid flashing the fan on a click. Wait for the drag threshold
        // before showing it. VoiceOver and keyboard openings have no press.
        if pressOrigin == nil { openList() }
        // Only a mouse-down outside this app. No global keyboard or motion monitoring.
        if outsideClick == nil {
            outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
                [weak self] _ in self?.dismissLauncher()
            }
        }
    }

    func dismissLauncher() {
        guard context != nil else { return }
        context = nil
        if let outsideClick {
            NSEvent.removeMonitor(outsideClick)
            self.outsideClick = nil
        }
        press = nil
        orderOut(nil)
        if search != nil {
            contentView = fan
            search = nil
        }
        searchFromFan = false
        onDismiss?()
    }

    override func resignKey() {
        super.resignKey()
        dismissLauncher()
    }

    private func openList() {
        showSearch(fromFan: false)
        makeKeyAndOrderFront(nil)
        if let search { makeFirstResponder(search.field) }
    }

    func showFan() {
        guard let context else { return }
        search = nil
        hasShadow = false
        highlight = 2
        updateFan(context)
        if contentView !== fan { contentView = fan }
        setFrame(StatusLauncherLayout.frame(size: StatusFanGeometry.size, button: context.buttonFrame,
                                             visible: context.visibleFrame), display: true)
        makeFirstResponder(nil)
    }

    private func updateFan(_ context: Context) {
        let view = StatusFanView(
            commands: context.catalog.fan, highlighted: highlight,
            application: context.application, mode: context.catalog.fan[highlight ?? 2]?.outputTitle(default: context.mode) ?? context.mode,
            historyCount: context.historyCount, recording: context.recording, appIcon: NSApp.applicationIconImage,
            onHoverIndex: { [weak self] index in
                guard let self, self.press == nil, self.search == nil else { return }
                self.highlightSlot(index ?? 2)
            },
            onActivate: { [weak self] index in self?.activateSlot(index) },
            onSearch: { [weak self] in self?.showSearch() },
            onHistory: { [weak self] in self?.choose(.history) },
            onSettings: { [weak self] in self?.choose(.settings) },
            onDetails: { [weak self] in self?.choose(.details) }
        )
        if let fan {
            fan.rootView = view
        } else {
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            fan = host
        }
    }

    private func highlightSlot(_ index: Int?) {
        guard let context, highlight != index else { return }
        highlight = index
        updateFan(context)
    }

    private func activateSlot(_ index: Int, keyboard: Bool = false) {
        guard let items = context?.catalog.fan, items.indices.contains(index),
              let item = items[index] else { dismissLauncher(); return }
        choose(item.id, keyboard: keyboard)
    }

    private func choose(_ id: StatusCommand.ID, keyboard: Bool = false) {
        guard context != nil else { return }
        if id == .more { showSearch(); return }
        onAction?(id, keyboard)
    }

    func dragStatusItem(to point: CGPoint) {
        guard press != nil, search == nil else { return }
        press?.track(point)
        if press?.dragged == true {
            if !isVisible {
                showFan()
                makeKeyAndOrderFront(nil)
            }
            highlightSlot(StatusFanGeometry.index(at: StatusLauncherLayout.localPoint(point, frame: frame)))
        }
    }

    func releaseStatusItem(at point: CGPoint) {
        guard var press else { return }
        press.track(point)
        self.press = nil
        // A release that first crossed the threshold cannot select a sector
        // the user never saw. The previous panel frame may belong to the list.
        guard !press.dragged || isVisible else { dismissLauncher(); return }
        switch press.release(at: point, frame: frame) {
        case .dismiss: dismissLauncher()
        case .show: openList()
        case .select(let index): activateSlot(index)
        }
    }

    private func showSearch(typing firstKey: NSEvent? = nil, fromFan: Bool = true) {
        guard let context else { return }
        press = nil
        if let search {
            search.field.selectText(nil)
            return
        }
        searchFromFan = fromFan
        hasShadow = true
        let state = StatusSearchState(catalog: context.catalog)
        search = state
        let view = StatusSearchView(state: state, application: context.application, mode: context.mode,
                                    appIcon: NSApp.applicationIconImage,
                                    activate: { [weak self] id in self?.choose(id) },
                                    back: { [weak self] in self?.showFan() }, showsUpdateReminder: true)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        contentView = host
        setFrame(StatusLauncherLayout.frame(size: StatusSearchView.size(for: context.catalog), button: context.buttonFrame,
                                             visible: context.visibleFrame), display: true)
        host.layoutSubtreeIfNeeded()
        if makeFirstResponder(state.field), let firstKey {
            // Forward the original event, not its characters. Pinyin/dead keys
            // must see the first composing keystroke in the real field editor.
            state.field.currentEditor()?.keyDown(with: firstKey)
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard isKeyWindow, event.window === self, event.type == .keyDown,
              let catalog = context?.catalog,
              let input = StatusLauncherInput.resolve(event, searching: search != nil,
                  composing: (firstResponder as? NSTextView)?.hasMarkedText() == true) else { return false }
        if event.isARepeat && !input.allowsRepeat { return true }
        switch input {
        case .escape: cancelOperation(nil)
        case .search: showSearch()
        case .type: showSearch(typing: event)
        case .settings: choose(.settings, keyboard: true)
        case .manual:
            if catalog.commands.contains(where: { $0.id == .manual }) { choose(.manual, keyboard: true) }
        case .move(let delta):
            if search == nil { showSearch() }
            search?.move(delta)
        case .step(let delta):
            highlightSlot(StatusLauncherLayout.next(in: catalog.fan, from: highlight ?? 2, step: delta))
        case .run:
            if let search {
                if let current = search.visibleCommand(at: search.selection) { choose(current.id, keyboard: true) }
            } else if let highlight { activateSlot(highlight, keyboard: true) }
        case .number(let index):
            // Hidden numbered actions could otherwise invoke an unseen HTTP workflow.
            if let search, search.matches.indices.contains(index), search.matches[index].id != .quit,
               let command = search.visibleCommand(at: index) {
                choose(command.id, keyboard: true)
            }
        }
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), handle(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if search == nil, event.type == .leftMouseDown {
            let local = CGPoint(x: event.locationInWindow.x, y: frame.height - event.locationInWindow.y)
            if StatusFanGeometry.isBackground(local) {
                dismissLauncher()
                return
            }
        }
        if !handle(event) { super.sendEvent(event) }
    }

    override func cancelOperation(_ sender: Any?) {
        guard (firstResponder as? NSTextView)?.hasMarkedText() != true else { return }
        if search != nil && searchFromFan { showFan() }
        else if let search, !search.field.stringValue.isEmpty { search.clear() }
        else { dismissLauncher() }
    }
}
