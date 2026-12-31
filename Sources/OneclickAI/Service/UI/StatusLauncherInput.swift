import AppKit

/// No global key tap. These bindings are resolved only by the key launcher window.
enum StatusLauncherInput: Equatable {
    case search, move(Int), run, number(Int), escape, settings, manual

    static func resolve(_ event: NSEvent, composing: Bool) -> Self? {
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
        guard modifiers.isEmpty else { return nil }
        switch event.keyCode {
        case 53: return .escape
        case 36, 76: return .run
        case 125, 48: return .move(1)
        case 126: return .move(-1)
        default: return nil // The search field owns text entry and caret movement.
        }
    }

    var allowsRepeat: Bool {
        if case .move = self { return true }
        return false
    }
}

enum StatusLauncherLayout {
    /// The menu bar can be on a screen with a negative origin. Anchor the list
    /// below the button even on displays with an auto-hidden menu bar.
    static func frame(size: CGSize, button: CGRect, visible: CGRect) -> CGRect {
        let x = min(max(button.midX - size.width / 2, visible.minX), visible.maxX - size.width)
        let top = min(visible.maxY, button.minY)
        return CGRect(x: x.rounded(), y: max(visible.minY, top - size.height - 2).rounded(),
                      width: size.width, height: size.height)
    }
}

/// AppKit owns pointer tracking and Command-drag reordering. Activating the
/// status item only opens a view. Running a command requires a separate choice.
enum StatusItemActivation {
    case list, details

    static func resolve(_ type: NSEvent.EventType?, modifiers: NSEvent.ModifierFlags) -> Self? {
        switch type {
        case .rightMouseUp: return .details
        case .leftMouseUp:
            guard !modifiers.contains(.command) else { return nil }
            return modifiers.contains(.control) ? .details : .list
        case .leftMouseDown, .leftMouseDragged, .rightMouseDown, .rightMouseDragged:
            return nil
        default: return .list // Keyboard and accessibility activation
        }
    }
}
