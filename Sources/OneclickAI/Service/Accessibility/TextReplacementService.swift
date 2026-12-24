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
        guard !Task.isCancelled, let originalElement = snapshot.focusedElement,
              FrontmostApplication.isCurrent(snapshot.application) else { return false }
        let replacement = mode == .appendAfterSelection
            ? Self.append(resultText, to: snapshot.rawText) : resultText

        // Never replace AXValue with a document captured before the network request.
        // A slow or unconfirmed AX write must not be followed by a duplicate paste.
        var settable = DarwinBoolean(false)
        let attribute = kAXSelectedTextAttribute as CFString
        let direct = AXUIElementIsAttributeSettable(originalElement, attribute, &settable) == .success && settable.boolValue
        // Even a capabilities query can wait for the editor. Validate its
        // focus, selection and current text after that wait, just before use.
        guard !Task.isCancelled, let element = accessibility.verifiedTarget(for: snapshot) else { return false }
        if direct {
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
        // Scan scalars, then use the complete first line break (including
        // CRLF). Long single-line selections need no grapheme segmentation.
        func newline(_ scalar: Unicode.Scalar) -> Bool {
            switch scalar.value {
            case 10...13, 0x85, 0x2028, 0x2029: true
            default: false
            }
        }
        guard let first = original.unicodeScalars.firstIndex(where: newline) else { return original + "\n" + result }
        let separator = String(original[first])
        let endsInBreak = original.unicodeScalars.last.map(newline) == true
        return original + (endsInBreak ? separator : separator + separator) + result
    }
}
