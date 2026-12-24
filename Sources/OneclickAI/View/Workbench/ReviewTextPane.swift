import SwiftUI

/// Temporary TextKit attributes and the gap marker are presentation only.
/// Moving between edits leaves any native text selection intact.
struct ReviewTextPane: NSViewRepresentable {
    let preview: DraftReview.Preview
    let excluded: Set<Int>
    let focus: Int?
    let reveal: Int
    let monospaced: Bool

    @MainActor
    final class Coordinator {
        var preview: DraftReview.Preview?
        var focusedRange: NSRange?
        var reveal: Int?
        var monospaced: Bool?
        private let marker = GapMarker()

        func show(_ range: NSRange?, in view: NSTextView) {
            marker.removeFromSuperview()
            guard let range else { return }
            let start = NSRange(location: range.location, length: 0)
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
            NativeTextPane(text: preview.text, monospaced: monospaced, label: tr("采用后的文本"), pointSize: 14)
                .apply(to: scroll)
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
            coordinator.show(range, in: view)
        }
    }
}
