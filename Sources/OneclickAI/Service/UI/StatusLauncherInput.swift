import AppKit

/// No global key tap. These bindings are resolved only by the key launcher window.
enum StatusLauncherInput: Equatable {
    case search, type, move(Int), step(Int), run, number(Int), escape, settings, manual

    static func resolve(_ event: NSEvent, searching: Bool, composing: Bool) -> Self? {
        guard event.type == .keyDown, !composing else { return nil }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let text = event.charactersIgnoringModifiers ?? ""
        if modifiers == .command {
            if text.lowercased() == "f" { return .search }
            if text == "," { return .settings }
            if text.lowercased() == "t" { return .manual }
            if let n = Int(text), (1...9).contains(n) { return .number(n - 1) }
            return nil
        }
        if event.keyCode == 48, modifiers == .shift { return .move(-1) }
        guard modifiers.isEmpty || modifiers == .shift else { return nil }
        if modifiers.isEmpty {
            switch event.keyCode {
            case 53: return .escape
            case 36, 76: return .run
            case 123 where !searching: return .step(-1)
            case 124 where !searching: return .step(1)
            case 125, 48: return .move(1)
            case 126: return .move(-1)
            default: break
            }
            if text == "/", !searching { return .search }
        }
        guard !searching, !text.isEmpty, text.unicodeScalars.allSatisfy({
            !CharacterSet.controlCharacters.contains($0) && !(0xF700...0xF8FF).contains($0.value)
        }) else { return nil }
        return .type
    }

    var allowsRepeat: Bool {
        switch self {
        case .move, .step, .type: true
        default: false
        }
    }
}

enum StatusLauncherLayout {
    /// The menu bar can be on a screen with a negative origin. Preserve the top
    /// edge when swapping modes, even on displays with an auto-hidden menu bar.
    static func frame(size: CGSize, button: CGRect, visible: CGRect) -> CGRect {
        let x = min(max(button.midX - size.width / 2, visible.minX), visible.maxX - size.width)
        let top = min(visible.maxY, button.minY)
        return CGRect(x: x.rounded(), y: max(visible.minY, top - size.height - 2).rounded(),
                      width: size.width, height: size.height)
    }

    static func next(in choices: [StatusCommand?], from index: Int, step: Int) -> Int? {
        guard !choices.isEmpty else { return nil }
        for offset in 1...choices.count {
            let next = (index + choices.count + offset * step) % choices.count
            if choices[next] != nil { return next }
        }
        return nil
    }

    static func localPoint(_ point: CGPoint, frame: CGRect) -> CGPoint {
        CGPoint(x: point.x - frame.minX, y: frame.maxY - point.y)
    }
}

/// A normal click leaves the menu open. Dragging off the fan (including a gap)
/// must cancel, never fall through to the highlighted default.
struct StatusItemPress {
    let origin: CGPoint
    private(set) var dragged = false

    mutating func track(_ point: CGPoint) {
        if hypot(point.x - origin.x, point.y - origin.y) >= 8 { dragged = true }
    }

    enum Release: Equatable {
        case show, dismiss, select(Int)
    }

    func release(at point: CGPoint, frame: CGRect) -> Release {
        guard dragged else { return .show }
        let local = StatusLauncherLayout.localPoint(point, frame: frame)
        guard let index = StatusFanGeometry.index(at: local) else { return .dismiss }
        return .select(index)
    }
}
