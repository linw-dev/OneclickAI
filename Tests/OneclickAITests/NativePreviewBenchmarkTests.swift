import AppKit
import OneclickCore
import SwiftUI
import Testing
@testable import OneclickAI

// Mount only the large JSON output branch of WorkbenchView. The same test
// source is copied into v1.3.1, where a pending result removes the entire pane.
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

private enum PreviewSite: String, CaseIterable { case front, middle, tail, selected }

@MainActor
private func measureJSONOutput(bytes: Int, site: PreviewSite) async throws {
    let unit = "提案 🧑🏾‍💻 簡繁體 café e\u{301} ABC "
    let opening = #"{"draft":""#, closing = #"","index":1}"#
    let budget = bytes - opening.utf8.count - closing.utf8.count - 1
    let (n, padding) = budget.quotientAndRemainder(dividingBy: unit.utf8.count)
    let head = site == .front ? 1 : site == .middle ? n / 2 : n - 1
    let prefix = opening + String(repeating: unit, count: head)
    let suffix = String(repeating: unit, count: n - head) + String(repeating: "i", count: padding) + closing
    let inputs = ["A", "B"].map { prefix + $0 + suffix }
    let expected = try inputs.map { try TextTool.formatJSON.apply(to: $0) }
    try #require(inputs.allSatisfy { $0.utf8.count == bytes })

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
        if site == .selected {
            previous.setSelectedRange(NSRange(location: 4, length: 7))
            try #require(previous.selectedRange().length == 7)
        }
        let index = (sample + 1) % 2
        let start = DispatchTime.now().uptimeNanoseconds
        model.edit(inputs[index])
        host.layoutSubtreeIfNeeded()
        let detached = model.isPreparing && model.result.isEmpty && result(in: host) == nil
        let current = try await mounted()
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        let reused = previous === current
        try #require(detached && model.hasCompletedChanges && !window.isVisible)
        try #require(model.result.utf8.elementsEqual(expected[index].utf8))
        try #require(current.string.utf8.elementsEqual(expected[index].utf8))
        try #require(current.window === window && !current.isEditable && current.usesFindBar)
        try #require(current.visibleRect.origin == .zero && current.selectedRange() == NSRange())
        try #require(!reused || site == .tail || site == .middle)
        if sample > 0 {
            print("JSONPreview,\(site.rawValue),\(bytes),\(sample),\(elapsed),\(reused ? 1 : 0)")
        }
        previous = current
    }
}

private enum PreviewFailure: Error { case timedOut }

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkJSONPreviewUpdate() async throws {
    print("JSONPreview,fixture,input_bytes,sample,elapsed_ns,reused")
    for bytes in [65_536, 262_144] {
        for site in PreviewSite.allCases { try await measureJSONOutput(bytes: bytes, site: site) }
    }
}
