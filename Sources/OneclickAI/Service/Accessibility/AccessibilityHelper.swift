import AppKit
import Carbon.HIToolbox
import ApplicationServices
import Foundation

@MainActor
final class AccessibilityHelper: ObservableObject {
    static let shared = AccessibilityHelper()

    @Published private(set) var isTrusted = false

    private let preprocessor = SelectionPreprocessor()
    private let pasteboardManager = PasteboardManager.shared

    private init() {
        isTrusted = refreshPermission(prompt: false)
    }

    @discardableResult
    func refreshPermission(prompt: Bool) -> Bool {
        // Only an explicit request may bring up the macOS permission alert.
        let trusted = prompt
            ? AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            : AXIsProcessTrusted()
        isTrusted = trusted
        return trusted
    }

    func openAccessibilitySettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
        ]

        for rawValue in candidates {
            guard let url = URL(string: rawValue) else { continue }
            if NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    func captureSelection(
        in application: FrontmostApplicationInfo,
        autoSelectionMode: AutoSelectionMode,
        includeFullText: Bool,
        needsAnchor: Bool
    ) async -> SelectionSnapshot? {
        guard isTrusted, FrontmostApplication.isCurrent(application), !IsSecureEventInputEnabled() else { return nil }
        let element = focusedElement(for: application)
        if let element, isSecure(element) { return nil }

        var range = element.flatMap(selectedRange)
        var selected = element.flatMap(selectedText)
        var autoSelected: AutoSelectionMode?
        // For an explicit selection, prefer AXSelectedText or a range query.
        // Fetching AXValue in a large document can copy megabytes across processes.
        if selected == nil, let element, let range, range.length > 0 {
            selected = stringForRange(of: element, range: range)
        }
        let needsExpansion = selected == nil && range?.length == 0 && autoSelectionMode != .disabled
        let needsFallback = selected == nil && (range?.length ?? 0) > 0
        let fullText = (includeFullText || needsExpansion || needsFallback)
            ? element.flatMap { stringValue(of: $0, attribute: kAXValueAttribute as CFString) }
            : nil
        if needsFallback {
            selected = SelectionSafety.substring(fullText, range: range)
        }

        if needsExpansion, let element, let fullText, let caret = range,
           let expanded = expandedRange(in: fullText, around: caret, mode: autoSelectionMode) {
            let target = CFRange(location: expanded.location, length: expanded.length)
            guard setSelectedRange(of: element, range: target) else { return nil }
            range = target
            selected = SelectionSafety.substring(fullText, range: target)
            autoSelected = autoSelectionMode
        }

        // A known empty range is a caret. Some IDEs copy a whole line when ⌘C
        // is pressed there, even with automatic selection disabled.
        if selected == nil, range?.length != 0 {
            selected = await pasteboardManager.copySelection(in: application, expectedLength: range?.length)
            // The asynchronous copy can finish after a switch to another
            // field in the same application. Verify the focus when available.
            guard selected != nil, !IsSecureEventInputEnabled() else { return nil }
            switch (element, focusedElement(for: application)) {
            case (nil, nil): break
            case let (initial?, active?):
                guard CFEqual(initial, active), !isSecure(active),
                      SelectionSafety.sameRange(range, selectedRange(of: active)) else { return nil }
            default: return nil
            }
        }
        guard let selected, !selected.isEmpty, !Task.isCancelled, FrontmostApplication.isCurrent(application) else { return nil }
        var selectionBounds: CGRect?
        var insertionBounds: CGRect?
        if needsAnchor, let element, let range {
            let end = CFRange(location: range.location + range.length, length: 0)
            insertionBounds = boundsForRange(of: element, range: end)
            if insertionBounds == nil {
                selectionBounds = boundsForRange(of: element, range: range)
            }
        }
        return .init(
            application: application,
            rawText: selected,
            fullText: includeFullText ? fullText : nil,
            processed: preprocessor.prepare(selected),
            focusedElement: element,
            selectedRange: range,
            selectionBounds: selectionBounds,
            insertionBounds: insertionBounds,
            capturedAt: Date(),
            autoSelectedMode: autoSelected
        )
    }

    /// Re-read the live selection immediately before acting on delayed AI output.
    func verifiedTarget(for snapshot: SelectionSnapshot) -> AXUIElement? {
        guard FrontmostApplication.isCurrent(snapshot.application), !IsSecureEventInputEnabled(),
              let original = snapshot.focusedElement,
              let element = focusedElement(for: snapshot.application), CFEqual(original, element),
              !isSecure(element) else { return nil }
        let range = selectedRange(of: element)
        var current = selectedText(of: element)
        if current == nil, let range, range.length > 0 {
            current = stringForRange(of: element, range: range)
                ?? SelectionSafety.substring(stringValue(of: element, attribute: kAXValueAttribute as CFString), range: range)
        }
        guard SelectionSafety.matches(
            original: snapshot.rawText, range: snapshot.selectedRange, current: current, currentRange: range
        ), !Task.isCancelled, !IsSecureEventInputEnabled(),
           FrontmostApplication.isCurrent(snapshot.application) else { return nil }
        return element
    }

    private func isSecure(_ element: AXUIElement) -> Bool {
        stringValue(of: element, attribute: kAXSubroleAttribute as CFString) == kAXSecureTextFieldSubrole
    }

    private func focusedElement(for application: FrontmostApplicationInfo) -> AXUIElement? {
        let app = AXUIElementCreateApplication(application.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.35)
        guard let element = focusedElement(in: app) ?? systemWideFocusedElement() else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid == application.processIdentifier else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.35)
        return element
    }

    private func focusedElement(in applicationElement: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(applicationElement, kAXFocusedUIElementAttribute as CFString, &value)
        guard error == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func systemWideFocusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &value)
        guard error == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func selectedText(of element: AXUIElement) -> String? {
        stringValue(of: element, attribute: kAXSelectedTextAttribute as CFString)
    }

    private func stringValue(of element: AXUIElement, attribute: CFString) -> String? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard error == .success, let value else { return nil }
        guard let string = value as? String ?? (value as? NSAttributedString)?.string,
              string.unicodeScalars.contains(where: { !CharacterSet.whitespacesAndNewlines.contains($0) })
        else { return nil }
        return string
    }

    private func selectedRange(of element: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value)
        guard error == .success, let value else { return nil }
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = value as! AXValue
        guard AXValueGetType(axValue) == .cfRange else { return nil }
        var range = CFRange(location: 0, length: 0)
        guard AXValueGetValue(axValue, .cfRange, &range) else { return nil }
        return SelectionSafety.valid(range) ? range : nil
    }

    func stringForRange(of element: AXUIElement, range: CFRange) -> String? {
        guard SelectionSafety.valid(range) else { return nil }
        var range = range
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var value: CFTypeRef?
        let error = AXUIElementCopyParameterizedAttributeValue(
            element, kAXStringForRangeParameterizedAttribute as CFString, parameter, &value
        )
        guard error == .success else { return nil }
        return value as? String
    }

    private func boundsForRange(of element: AXUIElement, range: CFRange) -> CGRect? {
        var selectedRange = range
        guard let parameter = AXValueCreate(.cfRange, &selectedRange) else {
            return nil
        }

        var value: CFTypeRef?
        let result = AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            parameter,
            &value
        )
        guard result == .success, let value else {
            return nil
        }
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = value as! AXValue
        guard AXValueGetType(axValue) == .cgRect else { return nil }

        var rect = CGRect.zero
        guard AXValueGetValue(axValue, .cgRect, &rect) else {
            return nil
        }
        guard rect.height > 0, let primary = NSScreen.screens.first else { return nil }
        // Accessibility uses a top-left origin; AppKit uses the primary screen's bottom left.
        return CGRect(x: rect.minX, y: primary.frame.maxY - rect.maxY, width: max(1, rect.width), height: rect.height)
    }

    private func setSelectedRange(of element: AXUIElement, range: CFRange) -> Bool {
        guard isAttributeSettable(on: element, attribute: kAXSelectedTextRangeAttribute as CFString) else {
            return false
        }

        var selectedRange = range
        guard let value = AXValueCreate(.cfRange, &selectedRange) else {
            return false
        }

        let result = AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value)
        return result == .success
    }

    private func expandedRange(in text: String, around selectedRange: CFRange, mode: AutoSelectionMode) -> NSRange? {
        let nsText = text as NSString
        guard nsText.length > 0, SelectionSafety.valid(selectedRange, length: nsText.length) else {
            return nil
        }

        let clampedLocation = max(0, min(selectedRange.location, nsText.length))
        let probeLocation = min(max(clampedLocation - (clampedLocation == nsText.length ? 1 : 0), 0), nsText.length - 1)
        let rawRange: NSRange

        switch mode {
        case .disabled:
            return nil
        case .currentLine:
            rawRange = nsText.lineRange(for: NSRange(location: probeLocation, length: 0))
        case .currentParagraph:
            rawRange = nsText.paragraphRange(for: NSRange(location: probeLocation, length: 0))
        }

        return trimTrailingAndLeadingNewlines(in: nsText, range: rawRange)
    }

    private func trimTrailingAndLeadingNewlines(in text: NSString, range: NSRange) -> NSRange? {
        var start = range.location
        var end = NSMaxRange(range)
        let newlineSet = CharacterSet.newlines

        while start < end {
            guard let scalar = UnicodeScalar(text.character(at: start)) else {
                break
            }
            if !newlineSet.contains(scalar) {
                break
            }
            start += 1
        }

        while end > start {
            guard let scalar = UnicodeScalar(text.character(at: end - 1)) else {
                break
            }
            if !newlineSet.contains(scalar) {
                break
            }
            end -= 1
        }

        guard end > start else {
            return nil
        }
        return NSRange(location: start, length: end - start)
    }

    private func isAttributeSettable(on element: AXUIElement, attribute: CFString) -> Bool {
        var settable = DarwinBoolean(false)
        let result = AXUIElementIsAttributeSettable(element, attribute, &settable)
        return result == .success && settable.boolValue
    }
}
