import AppKit

/// An action the user can run. The source selection and credentials do not
/// enter the palette. The caller provides a safe destination label for display.
struct ActionPaletteItem: Identifiable, Sendable {
    let target: ExecutionTriggerTarget
    let title: String
    let symbol: String
    let keywords: String
    let destination: String
    let output: String

    var id: ExecutionTriggerTarget { target }
    var isAI: Bool {
        if case .agent = target { return true }
        return false
    }

    static func matching(_ items: [Self], query: String, aiOnly: Bool) -> [Self] {
        let candidates = aiOnly ? items.filter(\.isAI) : items
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return candidates }
        let words = needle.split(whereSeparator: \.isWhitespace)
        var groups = [[Self]](repeating: [], count: 4)
        for item in candidates {
            let title = item.title.lowercased()
            if title == needle { groups[0].append(item) }
            else if title.hasPrefix(needle) { groups[1].append(item) }
            else if words.allSatisfy({ title.contains($0) }) { groups[2].append(item) }
            else {
                let aliases = (item.isAI ? "ai " : "http ") + item.keywords.lowercased()
                if words.allSatisfy({ title.contains($0) || aliases.contains($0) }) { groups[3].append(item) }
            }
        }
        return groups.flatMap { $0 }
    }
}

/// A blank manual draft must never fall back to reading a selection.
struct ActionPaletteRequest: Equatable {
    let target: ExecutionTriggerTarget
    let input: String?
    let instruction: String?

    init?(item: ActionPaletteItem, manual: Bool, draft: String, instruction: String?) {
        if manual && !draft.contains(where: { !$0.isWhitespace }) { return nil }
        if instruction != nil && !item.isAI { return nil }
        self.target = item.target
        self.input = manual ? draft : nil
        let note = instruction?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard instruction == nil || !note.isEmpty else { return nil }
        self.instruction = instruction == nil ? nil : note
    }
}

enum ActionPaletteKey: Equatable {
    case escape, search, settings, toggleManual, toggleInstruction, move(Int), run, number(Int)

    static func resolve(code: UInt16, text: String, flags: NSEvent.ModifierFlags,
                        composing: Bool, editingDraft: Bool, repeating: Bool) -> Self? {
        guard !composing else { return nil }
        let modifiers = flags.intersection([.command, .option, .control, .shift])
        if modifiers == .command {
            guard !repeating else { return nil }
            switch text.lowercased() {
            case "f": return .search
            case ",": return .settings
            case "t": return .toggleManual
            case "i": return .toggleInstruction
            default: break
            }
            if code == 36 || code == 76 { return .run }
            if let n = Int(text), (1...9).contains(n) { return .number(n - 1) }
        }
        guard modifiers.isEmpty else { return nil }
        if code == 53 && !repeating { return .escape }
        // Multiline editing retains unmodified Return and navigation keys.
        guard !editingDraft else { return nil }
        switch code {
        case 36, 76: return repeating ? nil : .run
        case 125: return .move(1)
        case 126: return .move(-1)
        default: return nil
        }
    }
}

enum ActionPaletteLayout {
    static let rowHeight: CGFloat = 50

    static func frame(pointer: CGPoint, visible: CGRect, count: Int, manual: Bool, instruction: Bool) -> CGRect {
        let inset: CGFloat = 10
        let area = visible.insetBy(dx: inset, dy: inset)
        let width = min(530, area.width)
        let rows = count == 0 ? 3 : min(9, max(3, count))
        let height = min(area.height, 116 + CGFloat(rows) * rowHeight + (manual ? 96 : 0) + (instruction ? 42 : 0))
        // Prefer below the selection, then above, then the nearest fitting frame.
        let x = pointer.x - width * 0.34
        var top = pointer.y - 12
        if top - height < area.minY && pointer.y + 12 + height <= area.maxY {
            top = pointer.y + 12 + height
        }
        return CGRect(x: min(max(x.rounded(), area.minX), area.maxX - width),
                      y: min(max((top - height).rounded(), area.minY), area.maxY - height),
                      width: width, height: height)
    }
}
