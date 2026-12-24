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
        let output = switch self {
        case .joinLines: try TextLines.join(input)
        case .uniqueLines: try TextLines.unique(input)
        case .cleanSpacing: try TextLines.normalizeSpaces(input)
        case .formatJSON: try JSONFormatter.format(input)
        }
        // Long final operations (e.g. string construction) can outlive a preview.
        try Task.checkCancellation()
        return output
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
