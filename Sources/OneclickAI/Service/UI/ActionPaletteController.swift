import AppKit
import SwiftUI

@MainActor
final class ActionPaletteController {
    static let shared = ActionPaletteController()
    var onPresentationChange: ((Bool) -> Void)?
    private var panel: ActionPalettePanel?
    private var outsideClick: Any?

    var isVisible: Bool { panel?.isVisible == true }

    func present(application: String, items: [ActionPaletteItem], manual: Bool,
                 preferred: ExecutionTriggerTarget? = nil, instruction: String? = nil, allowsSelection: Bool = true,
                 onRun: @escaping @MainActor (ExecutionTriggerTarget, String?, String?) -> Void,
                 onSettings: @escaping @MainActor () -> Void) {
        dismiss()
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return }
        let state = ActionPaletteState(application: application, items: items, manual: manual, preferred: preferred,
                                       instruction: instruction, allowsSelection: allowsSelection)
        let window = ActionPalettePanel(state: state, pointer: pointer, visible: screen.visibleFrame)
        panel = window
        onPresentationChange?(true)
        window.onDismiss = { [weak self] in self?.dismiss() }
        window.onSettings = { [weak self, weak window] in
            guard let self, let window, self.panel === window else { return }
            self.dismiss()
            onSettings()
        }
        window.onRun = { [weak self, weak window] request in
            guard let self, let window, self.panel === window else { return }
            self.dismiss()
            onRun(request.target, request.input, request.instruction)
        }
        window.present()
        guard panel === window else { return }
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak self, weak window] _ in
            guard let self, let window, self.panel === window else { return }
            self.dismiss()
        }
    }

    func dismiss() {
        guard let window = panel else { return }
        panel = nil
        if let outsideClick {
            NSEvent.removeMonitor(outsideClick)
            self.outsideClick = nil
        }
        window.onDismiss = nil
        window.onRun = nil
        window.onSettings = nil
        window.orderOut(nil)
        window.contentView = nil
        onPresentationChange?(false)
    }
}

/// A new window for each presentation bounds the lifetime of all drafts,
/// undo stacks and callbacks to the current invocation.
@MainActor
private final class ActionPalettePanel: NSPanel {
    private let state: ActionPaletteState
    private let pointer: CGPoint
    private let screenBounds: CGRect
    var onDismiss: (() -> Void)?
    var onSettings: (() -> Void)?
    var onRun: ((ActionPaletteRequest) -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(state: ActionPaletteState, pointer: CGPoint, visible: CGRect) {
        self.state = state
        self.pointer = pointer
        self.screenBounds = visible
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isRestorable = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        level = .popUpMenu
        title = tr("动作面板")
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        animationBehavior = .none
        acceptsMouseMovedEvents = true
    }

    func present() {
        let root = ActionPaletteView(state: state, perform: { [weak self] in self?.performAction($0) },
                                     choose: { [weak self] in self?.run($0) })
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        contentView = host
        resizePalette()
        makeKeyAndOrderFront(nil)
        focusInput()
    }

    private func resizePalette() {
        let frame = ActionPaletteLayout.frame(pointer: pointer, visible: screenBounds, count: state.items.count,
                                             manual: state.manual, instruction: state.addingInstruction)
        setFrame(frame, display: true)
        contentView?.layoutSubtreeIfNeeded()
    }

    private func focusInput() {
        if state.manual && !state.items.isEmpty { state.editor.focus() }
        else { makeFirstResponder(state.search) }
    }

    private func run(_ item: ActionPaletteItem) {
        guard !composing, state.matches.contains(where: { $0.id == item.id }) else { return }
        let note = state.addingInstruction ? state.instruction.stringValue : nil
        guard let request = ActionPaletteRequest(item: item, manual: state.manual, draft: state.draft,
                                                 instruction: note) else {
            if state.addingInstruction && !state.hasInstruction { makeFirstResponder(state.instruction) }
            else { focusInput() }
            return
        }
        onRun?(request)
    }

    private var composing: Bool {
        (firstResponder as? NSTextView)?.hasMarkedText() == true || state.editor.isComposing
    }

    private func performAction(_ action: ActionPaletteKey) {
        guard !composing else { return }
        switch action {
        case .escape: onDismiss?()
        case .settings: onSettings?()
        case .move(let delta): state.move(delta)
        case .search: state.search.selectText(nil)
        case .toggleManual, .toggleInstruction:
            if action == .toggleManual {
                guard !state.items.isEmpty, state.allowsSelection else { return }
                state.manual.toggle()
            } else {
                guard state.items.contains(where: \.isAI) else { return }
                state.toggleInstruction()
            }
            resizePalette()
            // SwiftUI has to attach the inserted field before we can focus it.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isKeyWindow else { return }
                self.contentView?.layoutSubtreeIfNeeded()
                if action == .toggleManual { self.focusInput() }
                else { self.makeFirstResponder(self.state.addingInstruction ? self.state.instruction : self.state.search) }
            }
        case .run:
            if let current = state.visibleTarget(at: state.selection) { run(current) }
            else if state.items.isEmpty { onSettings?() }
        case .number(let index):
            if let item = state.visibleTarget(at: index) { run(item) }
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard isKeyWindow, event.type == .keyDown, event.window === self,
              let action = ActionPaletteKey.resolve(code: event.keyCode, text: event.charactersIgnoringModifiers ?? "",
                  flags: event.modifierFlags, composing: composing, editingDraft: state.manual && firstResponder === state.editor.view,
                  repeating: event.isARepeat) else { return false }
        performAction(action)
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
        if !composing { onDismiss?() }
    }

    override func resignKey() {
        super.resignKey()
        onDismiss?()
    }
}
