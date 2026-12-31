import AppKit
import SwiftUI

@MainActor
final class ActionPaletteState: NSObject, ObservableObject, NSTextFieldDelegate {
    let application: String
    let items: [ActionPaletteItem]
    let allowsSelection: Bool
    let search = NSTextField()
    let instruction = NSTextField()
    let editor = NativeTextPane.Editor()
    @Published private(set) var matches: [ActionPaletteItem]
    @Published var manual: Bool
    @Published private(set) var addingInstruction = false
    @Published private(set) var query = ""
    @Published var draft = ""
    @Published private(set) var hasInstruction = false
    @Published var selection = 0
    var visibleRows: Set<ExecutionTriggerTarget> = []
    @Published private(set) var revealRequest = 0

    /// Never invoke a row scrolled out of view. The first keystroke reveals
    /// it for review, even if it was already selected before the user scrolled.
    func visibleTarget(at index: Int) -> ActionPaletteItem? {
        guard matches.indices.contains(index) else { return nil }
        let item = matches[index]
        selection = index
        guard visibleRows.contains(item.id) else {
            revealRequest &+= 1
            return nil
        }
        return item
    }

    init(application: String, items: [ActionPaletteItem], manual: Bool,
         preferred: ExecutionTriggerTarget? = nil, instruction note: String? = nil, allowsSelection: Bool = true) {
        self.items = items
        self.matches = items
        self.allowsSelection = allowsSelection
        self.manual = manual || !allowsSelection
        self.application = application
        super.init()
        for field in [search, instruction] {
            field.isBezeled = false
            field.drawsBackground = false
            field.focusRingType = .none
            field.usesSingleLineMode = true
            field.lineBreakMode = .byTruncatingTail
            field.font = .systemFont(ofSize: field === search ? 17 : 14)
            field.placeholderString = field === search ? tr("搜索动作") : tr("输入仅本次使用的 AI 指令")
            field.setAccessibilityLabel(field.placeholderString)
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            field.delegate = self
        }
        if let preferred, let index = items.firstIndex(where: { $0.id == preferred }) {
            selection = index
            if let note, !note.isEmpty, items[index].isAI {
                toggleInstruction()
                instruction.stringValue = note
                hasInstruction = true
            }
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        if notification.object as? NSTextField === search {
            filter(search.stringValue)
        } else if notification.object as? NSTextField === instruction {
            hasInstruction = instruction.stringValue.contains { !$0.isWhitespace }
        }
    }

    func clearSearch() {
        search.stringValue = ""
        filter("")
        search.selectText(nil)
    }

    func filter(_ value: String) {
        query = value
        matches = ActionPaletteItem.matching(items, query: value, aiOnly: addingInstruction)
        selection = 0
    }

    func toggleInstruction() {
        let active = current?.id
        addingInstruction.toggle()
        instruction.stringValue = ""
        hasInstruction = false
        if addingInstruction, !matches.contains(where: \.isAI) {
            search.stringValue = ""
            filter("")
        } else {
            filter(query)
            if let active, let index = matches.firstIndex(where: { $0.id == active }) { selection = index }
        }
    }

    var current: ActionPaletteItem? {
        matches.indices.contains(selection) ? matches[selection] : nil
    }

    func move(_ delta: Int) {
        guard !matches.isEmpty else { return }
        selection = (selection + matches.count + delta) % matches.count
    }
}
