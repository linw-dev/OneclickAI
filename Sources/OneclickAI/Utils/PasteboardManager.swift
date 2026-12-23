import AppKit
import Carbon.HIToolbox

struct PasteboardSnapshot {
    var items: [[NSPasteboard.PasteboardType: Data]]
    let changeCount: Int
}

@MainActor
final class PasteboardManager {
    static let shared = PasteboardManager()
    private let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    var changeCount: Int { pasteboard.changeCount }

    @discardableResult
    func copy(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    /// Don't disturb promised, concealed, or very large items that cannot be restored reliably.
    func capture() -> PasteboardSnapshot? {
        let initial = changeCount
        var items = [[NSPasteboard.PasteboardType: Data]]()
        var remaining = 16 * 1_024 * 1_024
        for item in pasteboard.pasteboardItems ?? [] {
            guard !item.types.contains(.init("org.nspasteboard.ConcealedType")) else { return nil }
            var data = [NSPasteboard.PasteboardType: Data]()
            for type in item.types {
                guard let payload = item.data(forType: type), payload.count <= remaining else { return nil }
                remaining -= payload.count
                data[type] = payload
            }
            items.append(data)
        }
        guard changeCount == initial else { return nil }
        return PasteboardSnapshot(items: items, changeCount: initial)
    }

    func writeTemporary(_ string: String, replacing snapshot: PasteboardSnapshot) -> Int? {
        let item = NSPasteboardItem()
        guard item.setString(string, forType: .string),
              item.setData(Data(), forType: .init("org.nspasteboard.TransientType")),
              changeCount == snapshot.changeCount else { return nil }
        let cleared = pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else {
            restore(snapshot, ifUnchangedSince: cleared)
            return nil
        }
        return changeCount
    }

    @discardableResult
    func restore(_ snapshot: PasteboardSnapshot, ifUnchangedSince expectedChangeCount: Int) -> Bool {
        let restored = snapshot.items.map { payloads in
            let item = NSPasteboardItem()
            for (type, data) in payloads { item.setData(data, forType: type) }
            return item
        }
        guard changeCount == expectedChangeCount else { return false }
        pasteboard.clearContents()
        return restored.isEmpty || pasteboard.writeObjects(restored)
    }

    func copySelection(in application: FrontmostApplicationInfo) async -> String? {
        guard let original = capture(), sendCommand(kVK_ANSI_C, to: application) else { return nil }
        let deadline = ContinuousClock.now + .milliseconds(250)
        while changeCount == original.changeCount, ContinuousClock.now < deadline {
            do { try await Task.sleep(for: .milliseconds(8)) } catch { return nil }
        }
        let copiedAt = changeCount
        guard copiedAt != original.changeCount, FrontmostApplication.isCurrent(application) else { return nil }
        let copied = pasteboard.string(forType: .string)
        guard restore(original, ifUnchangedSince: copiedAt) else { return nil }
        return copied
    }

    func paste(_ replacement: String, replacing original: PasteboardSnapshot, in application: FrontmostApplicationInfo) async -> Bool {
        guard let temporary = writeTemporary(replacement, replacing: original) else { return false }
        defer { restore(original, ifUnchangedSince: temporary) }
        guard sendCommand(kVK_ANSI_V, to: application) else { return false }
        // Paste is asynchronous. Keep the temporary item alive while the target reads it.
        try? await Task.sleep(for: .milliseconds(250))
        return changeCount == temporary
    }

    private func sendCommand(_ key: Int, to application: FrontmostApplicationInfo) -> Bool {
        let source = CGEventSource(stateID: .combinedSessionState)
        guard !Task.isCancelled, FrontmostApplication.isCurrent(application),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false) else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(application.processIdentifier)
        up.postToPid(application.processIdentifier)
        return true
    }
}
