import AppKit
import OneclickCore
import SwiftUI
import Testing
@testable import OneclickAI

// The input pane was inline in v1.3.0. Use the same bindings on both revisions
// without mounting the surrounding tools, settings or output view.
private struct BenchmarkDraftInput: View {
    @ObservedObject var model: WorkbenchModel

    var body: some View {
        NativeTextPane(text: model.input, monospaced: model.mode == .local && model.tool == .formatJSON,
                       label: "Input", inset: .zero, editor: model.inputEditor, onEdit: model.edit)
    }
}

@MainActor
private func measureDraftImport(
    _ source: String, replacingWith target: String, switchFont: Bool
) async throws -> UInt64 {
    let model = WorkbenchModel()
    defer { model.stop() }
    model.select(TextTool.formatJSON)
    model.replaceInput(with: source)
    if switchFont { model.select(.agent) }
    model.stop() // Cancel pending local previews before mounting the source.

    let frame = NSRect(x: 0, y: 0, width: 491, height: 326)
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    defer { window.contentView = nil; window.close() }
    try #require(!window.canBecomeKey && !window.canBecomeMain && !window.isVisible)
    let host = NSHostingView(rootView: BenchmarkDraftInput(model: model))
    host.frame = frame
    window.contentView = host

    // The keys differ even for equal-length drafts. Bound retries on systems
    // where SwiftUI defers a layout pass until the next main actor turn.
    @MainActor func render(_ key: UInt16) async -> Bool {
        for _ in 0..<32 {
            host.layoutSubtreeIfNeeded()
            if let storage = model.inputEditor.view?.textStorage, storage.length > 2,
               storage.mutableString.character(at: 2) == key { return true }
            await Task.yield()
        }
        return false
    }
    let mounted = await render((source as NSString).character(at: 2))
    try #require(mounted)
    let view = try #require(model.inputEditor.view)
    let manager = try #require(view.layoutManager)
    // Select the same Latin word after the midpoint, away from fallback runs.
    let text = source as NSString
    let middle = text.length / 2
    let selection = text.range(of: "Alpha", options: [], range: NSRange(location: middle, length: text.length - middle))
    try #require(selection.location != NSNotFound && view.window === window)
    try #require(view.isEditable && view.textContainerInset == .zero)
    view.setSelectedRange(selection)
    view.scrollRangeToVisible(selection)
    manager.ensureLayout(forCharacterRange: selection)
    let mono = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
    let initial = switchFont ? NSFont.systemFont(ofSize: 15) : mono
    try #require(view.typingAttributes[.font] as? NSFont == initial)
    try #require(view.string.utf8.elementsEqual(source.utf8))
    try #require(view.selectedRange() == selection && view.visibleRect.minY > 0)

    // Time model import, SwiftUI delivery and layout of the first character.
    // Tool completion, display and the correctness checks are outside the sample.
    let key = (target as NSString).character(at: 2)
    let start = DispatchTime.now().uptimeNanoseconds
    let accepted = model.openOffline(.input(target))
    let updated = await render(key)
    manager.ensureLayout(forCharacterRange: NSRange(location: 0, length: 1))
    let elapsed = DispatchTime.now().uptimeNanoseconds - start

    try #require(accepted && updated && model.mode == .local && model.inputEditor.view === view)
    try #require(view.layoutManager === manager && !view.hasMarkedText() && model.canRestore)
    try #require(model.input.utf8.elementsEqual(target.utf8) && view.string.utf8.elementsEqual(target.utf8))
    try #require(view.typingAttributes[.font] as? NSFont == mono && manager.firstUnlaidCharacterIndex() > 0)
    try #require(view.selectedRange() == NSRange() && view.visibleRect.minY == 0 && !window.isVisible)
    return elapsed
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_BENCHMARK"] == "1"))
func benchmarkNativeDraftImport() async throws {
    // Mixed-script JSON with native fallback fonts and a single long paragraph.
    let words = "\u{1F642} \u{6F14}\u{793A} ok  Alpha \u{1F332} \u{81EA}\u{52A8} \u{5B8C}\u{6BD5} "
    let source = "{\"note\":\" " + String(repeating: "task " + words, count: 2_200) + "\"}"
    let other = "{\"copy\":\" " + String(repeating: "read " + words, count: 2_200) + "\"}"
    let short = #"{"copy":"new"}"#
    try #require(source.utf16.count == 66_012 && source.utf16.count == other.utf16.count)
    try #require(source.utf8.count == other.utf8.count)

    print("NativeDraft,fixture,source_utf16,target_utf16,sample,elapsed_ns")
    for (name, target, switchFont) in [
        ("switch_short", short, true), ("same_short", short, false), ("switch_equal", other, true)
    ] {
        _ = try await measureDraftImport(source, replacingWith: target, switchFont: switchFont)
        for sample in 1...9 {
            let ns = try await measureDraftImport(source, replacingWith: target, switchFont: switchFont)
            print("NativeDraft,\(name),\(source.utf16.count),\(target.utf16.count),\(sample),\(ns)")
        }
    }
}
