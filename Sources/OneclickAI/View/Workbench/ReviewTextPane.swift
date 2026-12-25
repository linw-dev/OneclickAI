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
    var label = tr("采用后的文本")

    @MainActor
    final class Coordinator {
        var excluded = Set<Int>()
        var preview: DraftReview.Preview?
        var focusedRange: NSRange?
        var reveal: Int?
        var monospaced: Bool?
        private let marker = GapMarker()

        func requestReveal(_ range: NSRange?, offset: Int, in view: NSTextView) {
            marker.whenAttached = nil
            marker.removeFromSuperview()
            guard let range, let preview else { return }
            let show: @MainActor @Sendable () -> Void = { [weak self, weak view, weak preview, reveal] in
                guard let self, let view, let preview, self.preview === preview, self.reveal == reveal else { return }
                self.show(range, offset: offset, in: view)
            }
            // SwiftUI can update a detached editor. Wait for a real window
            // before asking TextKit to reveal a glyph or locate an empty gap.
            if view.window == nil {
                marker.frame = .zero
                marker.whenAttached = show
                view.addSubview(marker)
            } else {
                DispatchQueue.main.async(execute: show)
            }
        }

        private func show(_ range: NSRange, offset: Int, in view: NSTextView) {
            marker.removeFromSuperview()
            guard let window = view.window else { return }
            let start = NSRange(location: range.location + min(offset, range.length), length: 0)
            view.scrollRangeToVisible(start)
            // Accepted deletions and declined insertions have no glyph to
            // underline. Show a caret at the boundary without inserting text.
            guard range.length == 0 else { return }
            let rect = view.firstRect(forCharacterRange: start, actualRange: nil)
            let local = view.convert(window.convertFromScreen(rect), from: nil)
            marker.frame = NSRect(x: local.minX - 1, y: local.minY, width: 2, height: local.height)
            view.addSubview(marker)
        }
    }

    private final class GapMarker: NSView {
        var whenAttached: (@MainActor @Sendable () -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, let whenAttached else { return }
            self.whenAttached = nil
            DispatchQueue.main.async(execute: whenAttached)
        }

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
    private func replaceOneEdit(in storage: NSTextStorage, manager: NSLayoutManager, coordinator: Coordinator) -> Bool {
        guard let old = coordinator.preview, coordinator.monospaced == monospaced,
              !old.text.isEmpty, !preview.text.isEmpty else { return false }
        let changes = coordinator.excluded.symmetricDifference(excluded)
        guard changes.count == 1, let index = changes.first,
              old.ranges.indices.contains(index), preview.ranges.indices.contains(index),
              storage.length == old.text.utf16.count else { return false }
        let range = old.ranges[index]
        let next = preview.ranges[index]
        // Different comparisons can share a revision and reuse the same edit
        // IDs. Unchanged highlights must still cover the same text after a shift.
        guard old.ranges.count == preview.ranges.count, range.location == next.location else { return false }
        for i in preview.ranges.indices where i != index {
            let previous = old.ranges[i]
            let at = previous.location + (i > index ? next.length - range.length : 0)
            guard preview.ranges[i] == NSRange(location: at, length: previous.length) else { return false }
        }
        guard let before = Range(range, in: old.text),
              let after = Range(next, in: preview.text),
              old.text[..<before.lowerBound].utf8.elementsEqual(preview.text[..<after.lowerBound].utf8),
              old.text[before.upperBound...].utf8.elementsEqual(preview.text[after.upperBound...].utf8)
        else { return false }
        storage.replaceCharacters(in: range, with: String(preview.text[after]))
        if next.length > 0, excluded.contains(index) {
            manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: next)
        }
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
            let incremental = replaceOneEdit(in: storage, manager: manager, coordinator: coordinator)
            if !incremental {
                manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: NSRange(location: 0, length: storage.length))
                NativeTextPane(text: preview.text, monospaced: monospaced, label: label, pointSize: 14)
                    .apply(to: scroll)
            }

            // TextKit can discard temporary attributes when replacing a run.
            // Reapply only those which no longer cover an accepted range.
            let color = NSColor.systemGreen.withAlphaComponent(0.18)
            for (index, range) in preview.ranges.enumerated() where !excluded.contains(index) && range.length > 0 {
                if incremental {
                    var current = NSRange()
                    if manager.temporaryAttribute(.backgroundColor, atCharacterIndex: range.location,
                                                  effectiveRange: &current) as? NSColor == color,
                       NSMaxRange(current) >= NSMaxRange(range) { continue }
                }
                manager.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: range)
            }
            coordinator.excluded = excluded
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
        coordinator.requestReveal(range, offset: focusOffset, in: view)
    }
}
