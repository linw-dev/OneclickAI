import AppKit
import ApplicationServices

@MainActor
final class TextReplacementService {
    static let shared = TextReplacementService()

    private let accessibility = AccessibilityHelper.shared
    private var isWriting = false

    private init() {}

    func applyResult(
        _ resultText: String, mode: AIResultHandlingMode, snapshot: SelectionSnapshot,
        manual: Bool = false, isCurrent: @MainActor () -> Bool = { true }
    ) async -> WriteBackOutcome {
        guard !snapshot.isManualInput, mode == .replaceSelection || mode == .appendAfterSelection, !isWriting, !Task.isCancelled,
              resultText.contains(where: { !$0.isWhitespace }) else { return .notSent }
        isWriting = true
        defer { isWriting = false }

        guard accessibility.hasAccess(to: snapshot.application.bundleIdentifier) else { return .notSent }
        if manual {
            guard await FrontmostApplication.ensureActive(snapshot.application) else { return .notSent }
        }
        // Restoring focus can yield while the user closes the result or picks another answer.
        guard !Task.isCancelled, isCurrent(), let originalElement = snapshot.focusedElement,
              FrontmostApplication.isCurrent(snapshot.application) else { return .notSent }
        let replacement = mode == .appendAfterSelection
            ? Self.append(resultText, to: snapshot.rawText) : resultText

        // Never replace AXValue with a document captured before the network request.
        // A slow or unconfirmed AX write must not be followed by a duplicate paste.
        var settable = DarwinBoolean(false)
        let attribute = kAXSelectedTextAttribute as CFString
        let status = AXUIElementIsAttributeSettable(originalElement, attribute, &settable)
        guard status != .apiDisabled else { return .notSent }
        let direct = status == .success && settable.boolValue
        // Even a capabilities query can wait for the editor. Validate its
        // focus, selection and current text after that wait, just before use.
        guard !Task.isCancelled, let element = try? accessibility.verifiedTarget(for: snapshot),
              isCurrent() else { return .notSent }
        if direct {
            return .direct(AXUIElementSetAttributeValue(element, attribute, replacement as CFString))
        }

        guard let range = snapshot.selectedRange,
              let original = PasteboardManager.shared.captureForCommand(in: snapshot.application),
              (try? accessibility.verifiedTarget(for: snapshot)) != nil, isCurrent() else { return .notSent }
        let dispatch = await PasteboardManager.shared.paste(
            replacement, replacing: original, in: snapshot.application, isCurrent: isCurrent
        )
        return .paste(dispatch, expected: replacement) {
            let inserted = CFRange(location: range.location, length: replacement.utf16.count)
            guard accessibility.hasAccess(to: snapshot.application.bundleIdentifier) else { return nil }
            return try? accessibility.stringForRange(of: element, range: inserted)
        }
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
