/// A deterministic UTF-8 transformation. No file, network, clipboard or preference access.
public enum TextTool: String, CaseIterable, Identifiable, Sendable {
    case joinLines = "join-lines"
    case uniqueLines = "unique-lines"
    case cleanSpacing = "clean-spacing"
    case formatJSON = "format-json"

    public var id: Self { self }

    /// The input stays in memory. Cancellation is checked during long scans.
    public func apply(to input: String) throws -> String {
        try Task.checkCancellation()
        switch self {
        case .joinLines: return try TextLines.join(input)
        case .uniqueLines: return try TextLines.unique(input)
        case .cleanSpacing: return try TextLines.normalizeSpaces(input)
        case .formatJSON: return try JSONFormatter.format(input)
        }
    }
}

/// Run the same sequence in the workbench, a pipe or a Swift package.
/// A failing step throws before its output is made available to the caller.
public struct TextPipeline: Equatable, Sendable {
    public let steps: [TextTool]

    public init(_ steps: [TextTool]) {
        self.steps = steps
    }

    public func apply(to input: String) throws -> String {
        try steps.reduce(input) { text, tool in try tool.apply(to: text) }
    }
}
