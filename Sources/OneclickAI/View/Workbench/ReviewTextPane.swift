import OneclickReview
import SwiftUI

/// Temporary TextKit attributes and the gap marker are presentation only.
/// Moving between edits leaves any native text selection intact.
struct ReviewTextPane: NSViewRepresentable {
    let preview: DraftReview.Preview
    let excluded: Set<Int>
    let focus: Int?
    let reveal: Int
    let monospaced: Bool
    var focusOffset = 0

    @MainActor
    final class Coordinator {
        var excluded = Set<Int>()
        var preview: DraftReview.Preview?
        var focusedRange: NSRange?
        var reveal: Int?
        var monospaced: Bool?
        private let marker = GapMarker()

        func show(_ range: NSRange?, offset: Int, in view: NSTextView) {
            marker.removeFromSuperview()
            guard let range else { return }
            let start = NSRange(location: range.location + min(offset, range.length), length: 0)
            view.scrollRangeToVisible(start)
            // Accepted deletions and declined insertions have no glyph to
            // underline. Show a caret at the boundary without inserting text.
            guard range.length == 0, let window = view.window else { return }
            let rect = view.firstRect(forCharacterRange: start, actualRange: nil)
            let local = view.convert(window.convertFromScreen(rect), from: nil)
            marker.frame = NSRect(x: local.minX - 1, y: local.minY, width: 2, height: local.height)
            view.addSubview(marker)
        }
    }

    private final class GapMarker: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.controlAccentColor.setFill()
            bounds.fill()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSScrollView { NativeTextPane.makeScrollView() }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        apply(to: scroll, coordinator: context.coordinator)
    }

    /// A choice can change just a few letters in a long draft. Keep the rest
    /// of TextKit's layout if the surrounding bytes still match. A new draft,
    /// merged graphemes or several choices at once can require a full redraw.
    private func replaceOneEdit(in storage: NSTextStorage, coordinator: Coordinator) -> Bool {
        guard let old = coordinator.preview, coordinator.monospaced == monospaced,
              !old.text.isEmpty, !preview.text.isEmpty else { return false }
        let changes = coordinator.excluded.symmetricDifference(excluded)
        guard changes.count == 1, let index = changes.first,
              old.ranges.indices.contains(index), preview.ranges.indices.contains(index),
              storage.length == old.text.utf16.count else { return false }
        let range = old.ranges[index]
        guard let before = Range(range, in: old.text),
              let after = Range(preview.ranges[index], in: preview.text),
              old.text[..<before.lowerBound].utf8.elementsEqual(preview.text[..<after.lowerBound].utf8),
              old.text[before.upperBound...].utf8.elementsEqual(preview.text[after.upperBound...].utf8)
        else { return false }
        storage.replaceCharacters(in: range, with: String(preview.text[after]))
        return true
    }

    func apply(to scroll: NSScrollView, coordinator: Coordinator) {
        guard let view = scroll.documentView as? NSTextView,
              let manager = view.layoutManager, let storage = view.textStorage else { return }
        let changed = coordinator.preview !== preview || coordinator.monospaced != monospaced
        guard changed || coordinator.reveal != reveal else { return }

        if let old = coordinator.focusedRange, old.length > 0 {
            manager.removeTemporaryAttribute(.underlineStyle, forCharacterRange: old)
            manager.removeTemporaryAttribute(.underlineColor, forCharacterRange: old)
        }
        if changed {
            manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: NSRange(location: 0, length: storage.length))
            if !replaceOneEdit(in: storage, coordinator: coordinator) {
                NativeTextPane(text: preview.text, monospaced: monospaced, label: tr("采用后的文本"), pointSize: 14)
                    .apply(to: scroll)
            }
            coordinator.excluded = excluded
            for (index, range) in preview.ranges.enumerated() where !excluded.contains(index) && range.length > 0 {
                manager.addTemporaryAttribute(.backgroundColor, value: NSColor.systemGreen.withAlphaComponent(0.18),
                                              forCharacterRange: range)
            }
            coordinator.preview = preview
            coordinator.monospaced = monospaced
        }

        let range = focus.flatMap { preview.ranges.indices.contains($0) ? preview.ranges[$0] : nil }
        if let range, range.length > 0 {
            manager.addTemporaryAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, forCharacterRange: range)
            manager.addTemporaryAttribute(.underlineColor, value: NSColor.controlAccentColor, forCharacterRange: range)
        }
        coordinator.focusedRange = range
        coordinator.reveal = reveal
        // SwiftUI can make its first update before the document has a frame.
        DispatchQueue.main.async { [weak coordinator, weak view] in
            guard let coordinator, let view, coordinator.preview === preview, coordinator.reveal == reveal else { return }
            coordinator.show(range, offset: focusOffset, in: view)
        }
    }
}
