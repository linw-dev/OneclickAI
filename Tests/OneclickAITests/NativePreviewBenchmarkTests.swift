import AppKit
import OneclickCore
import SwiftUI
import Testing
@testable import OneclickAI

// Mount only the large JSON output branch of WorkbenchView. The same test
// source also runs in v1.4.0 and v1.3.1. Only v1.3.1 removes the entire pane.
private struct BenchmarkOutput: View {
    @ObservedObject var model: WorkbenchModel

    var body: some View {
        #if LEGACY_JSON_PREVIEW
        if model.result.isEmpty {
            Color.clear
        } else {
            NativeTextPane(text: model.result, monospaced: true, label: "Result")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        #else
        ZStack {
            JSONPreviewPane(text: model.isPreparing ? "" : model.result, label: "Result")
                .accessibilityHidden(model.isPreparing)
                .allowsHitTesting(!model.isPreparing)
            if model.isPreparing { Color.clear }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }
}

private enum PreviewSite: String, CaseIterable {
    case front, quarter, middle, tail, selected
    case selectedMiddle = "selected_middle"
}

@MainActor
private func measureJSONOutput(bytes: Int, site: PreviewSite) async throws {
    let unit = "提案 🧑🏾‍💻 簡繁體 café e\u{301} ABC "
    let opening = #"{"draft":""#, closing = #"","index":1}"#
    let budget = bytes - opening.utf8.count - closing.utf8.count - 1
    let (n, padding) = budget.quotientAndRemainder(dividingBy: unit.utf8.count)
    let head = switch site {
    case .front: 1
    case .quarter: n / 4 + 1
    case .middle, .selectedMiddle: n / 2
    case .tail, .selected: n - 1
    }
    let prefix = String(repeating: unit, count: head)
    let suffix = String(repeating: unit, count: n - head) + String(repeating: "i", count: padding)
    let drafts = ["A", "B"].map { prefix + $0 + suffix }
    let inputs = drafts.map { opening + $0 + closing }
    // Both revisions format the same unescaped value. Build the expected
    // bytes independently so a formatter bug cannot shorten its own test.
    let expected = drafts.map { "{\n  \"draft\": \"" + $0 + "\",\n  \"index\": 1\n}" }
    try #require(inputs.allSatisfy { $0.utf8.count == bytes })
    for (input, output) in zip(inputs, expected) {
        let formatted = try TextTool.formatJSON.apply(to: input)
        try #require(formatted.utf8.elementsEqual(output.utf8))
    }

    let model = WorkbenchModel()
    model.select(TextTool.formatJSON)
    model.replaceInput(with: inputs[0])
    let frame = NSRect(x: 0, y: 0, width: 566, height: 320)
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    defer { model.stop(); window.contentView = nil; window.close() }
    let host = NSHostingView(rootView: BenchmarkOutput(model: model))
    host.frame = frame
    window.contentView = host
    try #require(!window.isVisible && !window.canBecomeKey && !window.canBecomeMain)

    func result(in node: NSView) -> NSTextView? {
        if let field = node as? NSTextView { return field }
        for child in node.subviews {
            if let field = result(in: child) { return field }
        }
        return nil
    }

    // Include the normal 80 ms delay, formatting, SwiftUI delivery and
    // TextKit layout of the visible output. Never order a window on screen.
    func mounted() async throws -> NSTextView {
        let start = DispatchTime.now().uptimeNanoseconds
        while DispatchTime.now().uptimeNanoseconds - start < 15_000_000_000 {
            if !model.isPreparing {
                host.layoutSubtreeIfNeeded()
                if let view = result(in: host), let manager = view.layoutManager,
                   let container = view.textContainer, !view.visibleRect.isEmpty {
                    let origin = view.textContainerOrigin
                    let rect = view.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
                    manager.ensureLayout(forBoundingRect: rect, in: container)
                    return view
                }
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw PreviewFailure.timedOut
    }

    var previous = try await mounted()
    try #require(previous.string.utf8.elementsEqual(expected[0].utf8))
    for sample in 0...9 {
        let selected = site == .selected || site == .selectedMiddle
        if selected {
            previous.setSelectedRange(NSRange(location: 4, length: 7))
            try #require(previous.selectedRange().length == 7)
        }
        // Keep a strong reference through the sample so an old address
        // cannot be recycled by a different layout manager.
        let layout = try #require(previous.layoutManager)
        let index = (sample + 1) % 2
        let start = DispatchTime.now().uptimeNanoseconds
        model.edit(inputs[index])
        host.layoutSubtreeIfNeeded()
        let detached = model.isPreparing && model.result.isEmpty && result(in: host) == nil
        let current = try await mounted()
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        let reused = previous === current
        let reusedLayout = layout === current.layoutManager
        try #require(detached && model.hasCompletedChanges && !window.isVisible)
        try #require(model.result.utf8.elementsEqual(expected[index].utf8))
        try #require(current.string.utf8.elementsEqual(expected[index].utf8))
        try #require(current.window === window && !current.isEditable && current.usesFindBar)
        try #require(current.visibleRect.origin == .zero && current.selectedRange() == NSRange())
        try #require(!reused || (!selected && reusedLayout))
        try #require(!reusedLayout || site != .front)
        if selected {
            try #require(previous.window == nil && previous.selectedRange() == NSRange(location: 4, length: 7))
            try #require(previous.string.utf8.elementsEqual(expected[1 - index].utf8))
        }
        if sample > 0 {
            print("JSONPreview,\(site.rawValue),\(bytes),\(sample),\(elapsed),\(reused ? 1 : 0),\(reusedLayout ? 1 : 0)")
        }
        previous = current
    }
}

private enum PreviewFailure: Error { case timedOut }

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkJSONPreviewUpdate() async throws {
    print("JSONPreview,fixture,input_bytes,sample,elapsed_ns,reused,layout_reused")
    for bytes in [65_536, 262_144] {
        for site in PreviewSite.allCases { try await measureJSONOutput(bytes: bytes, site: site) }
    }
}
