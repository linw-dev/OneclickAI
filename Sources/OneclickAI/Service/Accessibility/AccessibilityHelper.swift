import AppKit
import Carbon.HIToolbox
import ApplicationServices
import Foundation

/// The 27.3 check without a target can succeed even when only one app is allowed.
/// Cache only the public option names, never an editor's authorization.
enum AccessibilityTrust: Sendable {
    case legacy
    case scoped(option: String, all: String)
    case unavailable

    static let system: Self = {
        guard #available(macOS 27.3, *) else { return .legacy }
        // Allow builds made with an older SDK to check per-app access on new systems.
        guard let image = dlopen(nil, RTLD_LAZY) else { return .unavailable }
        defer { dlclose(image) }
        func constant(_ name: String) -> String? {
            guard let address = dlsym(image, name),
                  let value = address.assumingMemoryBound(to: Unmanaged<CFString>?.self).pointee else { return nil }
            return value.takeUnretainedValue() as String
        }
        guard let option = constant("kAXTrustedCheckOptionTargetBundleIdentifier"),
              let all = constant("kAXTrustedCheckTargetAllApplications") else { return .unavailable }
        return .scoped(option: option, all: all)
    }()

    enum Target {
        case any, all, application(String)
    }

    func check(
        _ target: Target, prompt: Bool = false,
        plain: () -> Bool = { AXIsProcessTrusted() },
        evaluate: ([String: Any]) -> Bool = { AXIsProcessTrustedWithOptions($0 as CFDictionary) }
    ) -> Bool {
        var options = [String: Any]()
        switch target {
        case .any:
            break
        case .all:
            guard !prompt else { return false }
            switch self {
            case .legacy: break
            case .unavailable: return false
            case let .scoped(option, all): options[option] = all
            }
        case .application(let id):
            let unidentified = id.isEmpty || id == "unknown.bundle.identifier"
            guard id != Bundle.main.bundleIdentifier else { return false }
            switch self {
            case .legacy:
                if prompt && unidentified { return false }
            case .unavailable: return false
            case let .scoped(option, all):
                // A bundle must never be able to turn a targeted request into a global prompt.
                guard !unidentified, id != all else { return false }
                options[option] = id
            }
        }
        if prompt { options["AXTrustedCheckOptionPrompt"] = true }
        // macOS 27.2.1 can crash inside CFGetTypeID when the options
        // dictionary is empty. Use the plain API for every unscoped read.
        if options.isEmpty { return plain() }
        return evaluate(options)
    }
}

/// An editor may deny a request even when preflight succeeded. Distinguish
/// that refusal from a missing attribute so it never triggers a simulated copy.
enum AccessibilityReadError: Error {
    case denied

    static func succeeded(_ status: AXError) throws -> Bool {
        if status == .apiDisabled { throw Self.denied }
        return status == .success
    }
}

@MainActor
final class AccessibilityHelper: ObservableObject {
    static let shared = AccessibilityHelper()

    @Published private(set) var isTrusted = false
    @Published private(set) var isTrustedForAllApplications = false
    private(set) var lastSelectionAccessDenied = false

    nonisolated static var supportsTargetedAccess: Bool {
        if case .scoped = AccessibilityTrust.system { return true }
        return false
    }

    private let preprocessor = SelectionPreprocessor()
    private let pasteboardManager = PasteboardManager.shared

    private init() {
        refreshPermission(prompt: false)
    }

    /// A targeted denial does not revoke the user's grants for other editors.
    @discardableResult
    func refreshPermission(prompt: Bool, targetBundleIdentifier: String? = nil) -> Bool {
        let trust = AccessibilityTrust.system
        let target = targetBundleIdentifier.map(AccessibilityTrust.Target.application) ?? .any
        let allowed = trust.check(target, prompt: prompt)
        let any = targetBundleIdentifier == nil ? allowed : allowed || trust.check(.any)
        let all: Bool
        if case .legacy = trust { all = any } else { all = any && trust.check(.all) }
        if isTrusted != any { isTrusted = any }
        if isTrustedForAllApplications != all { isTrustedForAllApplications = all }
        return allowed
    }

    func hasAccess(to bundleIdentifier: String) -> Bool {
        AccessibilityTrust.system.check(.application(bundleIdentifier))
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
        lastSelectionAccessDenied = false
        do {
            return try await readSelection(in: application, autoSelectionMode: autoSelectionMode,
                                           includeFullText: includeFullText, needsAnchor: needsAnchor)
        } catch {
            lastSelectionAccessDenied = true
            return nil
        }
    }

    private func readSelection(
        in application: FrontmostApplicationInfo,
        autoSelectionMode: AutoSelectionMode,
        includeFullText: Bool,
        needsAnchor: Bool
    ) async throws -> SelectionSnapshot? {
        guard FrontmostApplication.isCurrent(application), !IsSecureEventInputEnabled() else { return nil }
        guard hasAccess(to: application.bundleIdentifier) else { throw AccessibilityReadError.denied }
        let element = try focusedElement(for: application)
        if let element, try isSecure(element) { return nil }

        var range = try element.flatMap(selectedRange)
        var selected = try element.flatMap(selectedText)
        var autoSelected: AutoSelectionMode?
        // For an explicit selection, prefer AXSelectedText or a range query.
        // Fetching AXValue in a large document can copy megabytes across processes.
        if selected == nil, let element, let range, range.length > 0 {
            selected = try stringForRange(of: element, range: range)
        }
        let needsExpansion = selected == nil && range?.length == 0 && autoSelectionMode != .disabled
        let needsFallback = selected == nil && (range?.length ?? 0) > 0
        let fullText = (includeFullText || needsExpansion || needsFallback)
            ? try element.flatMap { try stringValue(of: $0, attribute: kAXValueAttribute as CFString) }
            : nil
        if needsFallback {
            selected = SelectionSafety.substring(fullText, range: range)
        }

        if needsExpansion, let element, let fullText, let caret = range,
           let expanded = expandedRange(in: fullText, around: caret, mode: autoSelectionMode) {
            let target = CFRange(location: expanded.location, length: expanded.length)
            guard try setSelectedRange(of: element, range: target) else { return nil }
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
            guard hasAccess(to: application.bundleIdentifier) else { throw AccessibilityReadError.denied }
            guard selected != nil, !IsSecureEventInputEnabled() else { return nil }
            switch (element, try focusedElement(for: application)) {
            case (nil, nil): break
            case let (initial?, active?):
                guard CFEqual(initial, active), try !isSecure(active),
                      try SelectionSafety.sameRange(range, selectedRange(of: active)) else { return nil }
            default: return nil
            }
        }
        guard let selected, !selected.isEmpty, !Task.isCancelled, FrontmostApplication.isCurrent(application) else { return nil }
        var selectionBounds: CGRect?
        var insertionBounds: CGRect?
        if needsAnchor, let element, let range {
            let end = CFRange(location: range.location + range.length, length: 0)
            insertionBounds = try boundsForRange(of: element, range: end)
            if insertionBounds == nil {
                selectionBounds = try boundsForRange(of: element, range: range)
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
    func verifiedTarget(for snapshot: SelectionSnapshot) throws -> AXUIElement? {
        guard FrontmostApplication.isCurrent(snapshot.application), !IsSecureEventInputEnabled(),
              hasAccess(to: snapshot.application.bundleIdentifier), let original = snapshot.focusedElement,
              let element = try focusedElement(for: snapshot.application), CFEqual(original, element),
              try !isSecure(element) else { return nil }
        let range = try selectedRange(of: element)
        var current = try selectedText(of: element)
        if current == nil, let range, range.length > 0 {
            current = try stringForRange(of: element, range: range)
                ?? SelectionSafety.substring(stringValue(of: element, attribute: kAXValueAttribute as CFString), range: range)
        }
        guard SelectionSafety.matches(
            original: snapshot.rawText, range: snapshot.selectedRange, current: current, currentRange: range
        ), !Task.isCancelled, !IsSecureEventInputEnabled(),
           FrontmostApplication.isCurrent(snapshot.application) else { return nil }
        return element
    }

    private func isSecure(_ element: AXUIElement) throws -> Bool {
        try stringValue(of: element, attribute: kAXSubroleAttribute as CFString) == kAXSecureTextFieldSubrole
    }

    private func focusedElement(for application: FrontmostApplicationInfo) throws -> AXUIElement? {
        let app = AXUIElementCreateApplication(application.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.35)
        guard let element = try focusedElement(in: app) ?? focusedElement(in: AXUIElementCreateSystemWide())
        else { return nil }
        var pid: pid_t = 0
        guard try AccessibilityReadError.succeeded(AXUIElementGetPid(element, &pid)),
              pid == application.processIdentifier else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.35)
        return element
    }

    private func focusedElement(in applicationElement: AXUIElement) throws -> AXUIElement? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(applicationElement, kAXFocusedUIElementAttribute as CFString, &value)
        guard try AccessibilityReadError.succeeded(error), let value,
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func selectedText(of element: AXUIElement) throws -> String? {
        try stringValue(of: element, attribute: kAXSelectedTextAttribute as CFString)
    }

    private func stringValue(of element: AXUIElement, attribute: CFString) throws -> String? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard try AccessibilityReadError.succeeded(error), let value else { return nil }
        guard let string = value as? String ?? (value as? NSAttributedString)?.string,
              string.unicodeScalars.contains(where: { !CharacterSet.whitespacesAndNewlines.contains($0) })
        else { return nil }
        return string
    }

    private func selectedRange(of element: AXUIElement) throws -> CFRange? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value)
        guard try AccessibilityReadError.succeeded(error), let value else { return nil }
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = value as! AXValue
        guard AXValueGetType(axValue) == .cfRange else { return nil }
        var range = CFRange(location: 0, length: 0)
        guard AXValueGetValue(axValue, .cfRange, &range) else { return nil }
        return SelectionSafety.valid(range) ? range : nil
    }

    func stringForRange(of element: AXUIElement, range: CFRange) throws -> String? {
        guard SelectionSafety.valid(range) else { return nil }
        var range = range
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var value: CFTypeRef?
        let error = AXUIElementCopyParameterizedAttributeValue(
            element, kAXStringForRangeParameterizedAttribute as CFString, parameter, &value
        )
        guard try AccessibilityReadError.succeeded(error) else { return nil }
        return value as? String
    }

    private func boundsForRange(of element: AXUIElement, range: CFRange) throws -> CGRect? {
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

    private func setSelectedRange(of element: AXUIElement, range: CFRange) throws -> Bool {
        var settable = DarwinBoolean(false)
        let attribute = kAXSelectedTextRangeAttribute as CFString
        let status = AXUIElementIsAttributeSettable(element, attribute, &settable)
        guard try AccessibilityReadError.succeeded(status), settable.boolValue else { return false }

        var selectedRange = range
        guard let value = AXValueCreate(.cfRange, &selectedRange) else {
            return false
        }

        return try AccessibilityReadError.succeeded(AXUIElementSetAttributeValue(element, attribute, value))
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
}
