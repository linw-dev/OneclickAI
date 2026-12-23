import AppKit
import ApplicationServices

@MainActor
final class TextReplacementService {
    static let shared = TextReplacementService()

    private let accessibility = AccessibilityHelper.shared
    private var isWriting = false

    private init() {}

    func applyResult(
        _ resultText: String, mode: AIResultHandlingMode, snapshot: SelectionSnapshot, manual: Bool = false
    ) async -> Bool {
        guard mode != .showFloatingPanel, !isWriting, !Task.isCancelled,
              resultText.contains(where: { !$0.isWhitespace }) else { return false }
        isWriting = true
        defer { isWriting = false }

        if manual {
            guard await FrontmostApplication.ensureActive(snapshot.application) else { return false }
        }
        guard let element = accessibility.verifiedTarget(for: snapshot) else { return false }
        let replacement = mode == .appendAfterSelection
            ? Self.append(resultText, to: snapshot.rawText) : resultText

        // Never replace AXValue with a document captured before the network request.
        // A slow or unconfirmed AX write must not be followed by a duplicate paste.
        var settable = DarwinBoolean(false)
        let attribute = kAXSelectedTextAttribute as CFString
        if AXUIElementIsAttributeSettable(element, attribute, &settable) == .success, settable.boolValue {
            return AXUIElementSetAttributeValue(element, attribute, replacement as CFString) == .success
        }

        guard let range = snapshot.selectedRange,
              let original = PasteboardManager.shared.capture(),
              accessibility.verifiedTarget(for: snapshot) != nil,
              await PasteboardManager.shared.paste(replacement, replacing: original, in: snapshot.application) else {
            return false
        }
        let inserted = CFRange(location: range.location, length: replacement.utf16.count)
        return accessibility.stringForRange(of: element, range: inserted)?.utf8.elementsEqual(replacement.utf8) == true
    }

    nonisolated static func append(_ result: String, to original: String) -> String {
        guard !original.isEmpty else { return result }
        guard !result.isEmpty else { return original }
        let separator = original.contains("\n") && !original.hasSuffix("\n") ? "\n\n" : "\n"
        return original + separator + result
    }
}
