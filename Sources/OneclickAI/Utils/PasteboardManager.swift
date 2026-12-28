import AppKit
import Carbon.HIToolbox

/// Restoration can fail after the editor has already received the paste.
enum PasteDispatch: Equatable, Sendable {
    case notPosted
    case posted(clipboardRestored: Bool)
}

@MainActor
struct PasteboardSnapshot {
    fileprivate let items: [NSPasteboardItem]
    let changeCount: Int
}

@MainActor
final class PasteboardManager {
    static let shared = PasteboardManager()
    private let pasteboard: NSPasteboard

    // A grant for one editor need not include permission to synthesize keystrokes.
    private let canSendCommand: @MainActor (String) -> Bool

    init(
        pasteboard: NSPasteboard = .general,
        canSendCommand: @escaping @MainActor (String) -> Bool = {
            AccessibilityHelper.shared.hasAccess(to: $0) && CGPreflightPostEventAccess()
        }
    ) {
        self.pasteboard = pasteboard
        self.canSendCommand = canSendCommand
    }

    var changeCount: Int { pasteboard.changeCount }

    private static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    private static let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")

    @discardableResult
    func copy(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    /// Never treat an unreadable pasteboard as empty. Check every item's
    /// markers before requesting data, including lazy representations.
    func capture() -> PasteboardSnapshot? {
        #if compiler(>=6.1)
        if #available(macOS 15.4, *), pasteboard.accessBehavior == .alwaysDeny { return nil }
        #endif
        let initial = changeCount
        guard let contents = pasteboard.pasteboardItems,
              contents.allSatisfy({ Self.canUse($0) }) else { return nil }
        var items = [NSPasteboardItem]()
        var remaining = 16 * 1_024 * 1_024
        for item in contents {
            // Readers may prefer the first supported type. Build a new item
            // in the original order before disturbing the clipboard.
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let payload = item.data(forType: type), payload.count <= remaining,
                      copy.setData(payload, forType: type) else { return nil }
                remaining -= payload.count
            }
            items.append(copy)
        }
        guard changeCount == initial else { return nil }
        return PasteboardSnapshot(items: items, changeCount: initial)
    }

    private static func canUse(_ item: NSPasteboardItem) -> Bool {
        let types = item.types
        return !types.isEmpty && !types.contains(concealed) && !types.contains(transient)
    }

    func writeTemporary(_ string: String, replacing snapshot: PasteboardSnapshot) -> Int? {
        let item = NSPasteboardItem()
        guard item.setString(string, forType: .string),
              item.setData(Data(), forType: Self.transient),
              changeCount == snapshot.changeCount else { return nil }
        let cleared = pasteboard.prepareForNewContents(with: .currentHostOnly)
        guard pasteboard.writeObjects([item]) else {
            restore(snapshot, ifUnchangedSince: cleared)
            return nil
        }
        return changeCount == cleared ? cleared : nil
    }

    @discardableResult
    func restore(_ snapshot: PasteboardSnapshot, ifUnchangedSince expectedChangeCount: Int) -> Bool {
        guard changeCount == expectedChangeCount else { return false }
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        return snapshot.items.isEmpty || pasteboard.writeObjects(snapshot.items)
    }

    func captureForCommand(in application: FrontmostApplicationInfo) -> PasteboardSnapshot? {
        guard canSendCommand(application.bundleIdentifier) else { return nil }
        return capture()
    }

    func copySelection(in application: FrontmostApplicationInfo, expectedLength: Int?) async -> String? {
        guard let original = captureForCommand(in: application), sendCommand(kVK_ANSI_C, to: application) else { return nil }
        let deadline = ContinuousClock.now + .milliseconds(250)
        while changeCount == original.changeCount, ContinuousClock.now < deadline {
            do { try await Task.sleep(for: .milliseconds(8)) } catch { return nil }
        }
        guard !Task.isCancelled, canSendCommand(application.bundleIdentifier),
              FrontmostApplication.isCurrent(application) else { return nil }
        return consumeSelection(replacing: original, expectedLength: expectedLength)
    }

    /// A change alone doesn't prove it was our copy command. Leave ambiguous
    /// writes intact and keep their contents out of subsequent requests.
    func consumeSelection(replacing original: PasteboardSnapshot, expectedLength: Int?) -> String? {
        let copiedAt = changeCount
        guard copiedAt == original.changeCount &+ 1,
              let items = pasteboard.pasteboardItems, items.count == 1, Self.canUse(items[0]),
              let copied = items[0].string(forType: .string), !copied.isEmpty,
              expectedLength == nil || copied.utf16.count == expectedLength,
              restore(original, ifUnchangedSince: copiedAt) else { return nil }
        return copied
    }

    func paste(_ replacement: String, replacing original: PasteboardSnapshot, in application: FrontmostApplicationInfo,
               isCurrent: @MainActor () -> Bool) async -> PasteDispatch {
        guard canSendCommand(application.bundleIdentifier) else { return .notPosted }
        return await paste(replacement, replacing: original) {
            isCurrent() && sendCommand(kVK_ANSI_V, to: application)
        }
    }

    func paste(_ replacement: String, replacing original: PasteboardSnapshot, send: () -> Bool) async -> PasteDispatch {
        guard !Task.isCancelled, let temporary = writeTemporary(replacement, replacing: original) else { return .notPosted }
        guard !Task.isCancelled, changeCount == temporary, send() else {
            restore(original, ifUnchangedSince: temporary)
            return .notPosted
        }
        // A posted paste can't be recalled. Even if our task is cancelled, do
        // not restore unrelated data while the target may still be reading.
        await withCheckedContinuation { continuation in
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(250)) {
                continuation.resume()
            }
        }
        return .posted(clipboardRestored: restore(original, ifUnchangedSince: temporary))
    }

    private func sendCommand(_ key: Int, to application: FrontmostApplicationInfo) -> Bool {
        let source = CGEventSource(stateID: .combinedSessionState)
        guard !Task.isCancelled, canSendCommand(application.bundleIdentifier),
              !IsSecureEventInputEnabled(), FrontmostApplication.isCurrent(application),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false) else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(application.processIdentifier)
        up.postToPid(application.processIdentifier)
        return true
    }
}
