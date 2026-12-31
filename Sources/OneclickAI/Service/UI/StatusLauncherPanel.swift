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
        let buttonFrame: CGRect
        let visibleFrame: CGRect
    }

    private var search: StatusSearchState?
    var visibleActionCount: Int { search?.visibleRows.count ?? 0 }
    private var outsideClick: Any?
    var onAction: ((StatusCommand.ID, Bool) -> Void)?
    var onDismiss: (() -> Void)?

    init() {
        super.init(contentRect: CGRect(origin: .zero, size: StatusSearchView.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isRestorable = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        level = .popUpMenu
        title = "OneclickAI"
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        animationBehavior = .none
        acceptsMouseMovedEvents = true
    }

    func present(_ context: Context) {
        let state = StatusSearchState(catalog: context.catalog)
        search = state
        let view = StatusSearchView(state: state, application: context.application, mode: context.mode,
                                    appIcon: NSApp.applicationIconImage,
                                    activate: { [weak self] id in self?.choose(id) },
                                    showsUpdateReminder: true)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        contentView = host
        let size = StatusSearchView.size(for: context.catalog)
        setFrame(StatusLauncherLayout.frame(size: size, button: context.buttonFrame, visible: context.visibleFrame),
                 display: true)
        host.layoutSubtreeIfNeeded()
        makeKeyAndOrderFront(nil)
        makeFirstResponder(state.field)
        // Only a mouse-down outside this app. No global keyboard or motion monitoring.
        if outsideClick == nil {
            outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
                [weak self] _ in self?.dismissLauncher()
            }
        }
    }

    func dismissLauncher() {
        guard search != nil else { return }
        search = nil
        if let outsideClick {
            NSEvent.removeMonitor(outsideClick)
            self.outsideClick = nil
        }
        orderOut(nil)
        contentView = nil
        onDismiss?()
    }

    override func resignKey() {
        super.resignKey()
        dismissLauncher()
    }

    private func choose(_ id: StatusCommand.ID, keyboard: Bool = false) {
        guard search != nil else { return }
        onAction?(id, keyboard)
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard isKeyWindow, event.window === self, event.type == .keyDown, let search,
              let input = StatusLauncherInput.resolve(event,
                  composing: (firstResponder as? NSTextView)?.hasMarkedText() == true) else { return false }
        if event.isARepeat && !input.allowsRepeat { return true }
        switch input {
        case .escape: cancelOperation(nil)
        case .search: search.field.selectText(nil)
        case .settings: choose(.settings, keyboard: true)
        case .manual:
            if search.catalog.commands.contains(where: { $0.id == .manual }) { choose(.manual, keyboard: true) }
        case .move(let delta): search.move(delta)
        case .run:
            if let current = search.visibleCommand(at: search.selection) { choose(current.id, keyboard: true) }
        case .number(let index):
            // Hidden numbered actions could otherwise invoke an unseen HTTP workflow.
            if search.matches.indices.contains(index), search.matches[index].id != .quit,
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
        if !handle(event) { super.sendEvent(event) }
    }

    override func cancelOperation(_ sender: Any?) {
        guard (firstResponder as? NSTextView)?.hasMarkedText() != true else { return }
        if let search, !search.field.stringValue.isEmpty { search.clear() }
        else { dismissLauncher() }
    }
}
