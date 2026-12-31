import AppKit
import ApplicationServices
import Foundation

struct HistoryRecord: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var createdAt: Date
    var applicationName: String
    var bundleIdentifier: String
    var agentName: String
    var serviceName: String
    var sourceText: String
    var outputText: String
    var detectedLanguage: String
    var autoApplied: Bool
    var notes: String
}

struct FrontmostApplicationInfo: Hashable, Sendable {
    var displayName: String
    var bundleIdentifier: String
    var processIdentifier: pid_t

    var runningApplication: NSRunningApplication? {
        NSRunningApplication(processIdentifier: processIdentifier)
    }
}

struct PreparedSelection: Hashable, Sendable {
    var text: String
    var segments: [String]
    var wasNormalized: Bool
    var shouldIgnore: Bool
    var ignoreReason: String?
}

struct SelectionSnapshot {
    var application: FrontmostApplicationInfo
    var rawText: String
    var fullText: String?
    var processed: PreparedSelection
    var focusedElement: AXUIElement?
    var selectedRange: CFRange?
    var selectionBounds: CGRect?
    var insertionBounds: CGRect?
    var capturedAt: Date
    var autoSelectedMode: AutoSelectionMode?
    var isManualInput = false

    var preferredResultWindowAnchorBounds: CGRect? {
        insertionBounds ?? selectionBounds
    }
}

struct AIServiceExecutionResult: Hashable, Sendable {
    var displayText: String
    var applyText: String
    var service: AIServiceConfig
    var rawText: String

    init(
        text: String,
        service: AIServiceConfig,
        rawText: String
    ) {
        self.displayText = text
        self.applyText = text
        self.service = service
        self.rawText = rawText
    }

    init(
        displayText: String,
        applyText: String,
        service: AIServiceConfig,
        rawText: String
    ) {
        self.displayText = displayText
        self.applyText = applyText
        self.service = service
        self.rawText = rawText
    }

    var text: String {
        displayText
    }
}

struct AIServiceParallelResult: Identifiable, Hashable, Sendable {
    var id: UUID { service.id }
    var service: AIServiceConfig
    var text: String?
    var errorMessage: String?
    var isPrimary: Bool

    var isSuccess: Bool {
        text?.isEmpty == false
    }
}

struct AIServiceExecutionBundle: Hashable, Sendable {
    var primary: AIServiceExecutionResult
    var parallelResults: [AIServiceParallelResult] = []
}
