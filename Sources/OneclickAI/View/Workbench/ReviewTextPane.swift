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
    var sessionID: UUID?
    var readingSelection: ReadingSelection?
    var label = tr("采用后的文本")
    var isReference = false

    // Refining a copy temporarily removes this pane. Keep only the native
    // ranges for one return to this exact, immutable preview.
    @MainActor
    final class ReadingSelection {
        private weak var view: NSTextView?
        private weak var savedPreview: DraftReview.Preview?
        private weak var visiblePreview: DraftReview.Preview?
        private var wasFirstResponder = false
        private var ranges = [NSValue]()
        private var affinity = NSSelectionAffinity.downstream

        func field(for preview: DraftReview.Preview) -> NSTextView? {
            visiblePreview === preview ? view : nil
        }

        func remember(_ preview: DraftReview.Preview) {
            visiblePreview = nil
            savedPreview = nil
            ranges.removeAll()
            guard let view, !view.hasMarkedText(), view.selectedRange().length > 0,
                  WorkbenchText.equal(WorkbenchText.snapshot(view.string), preview.text) else { return }
            let selected = view.selectedRanges
            guard selected.allSatisfy({ Range($0.rangeValue, in: preview.text) != nil }) else { return }
            wasFirstResponder = view.window?.firstResponder === view
            ranges = selected
            affinity = view.selectionAffinity
            savedPreview = preview
        }

        func attach(_ next: NSTextView, preview: DraftReview.Preview) {
            visiblePreview = preview
            guard view !== next else { return }
            view = next
            defer {
                savedPreview = nil
                ranges.removeAll()
            }
            guard savedPreview === preview, !ranges.isEmpty, !next.hasMarkedText(),
                  next.selectedRange() == NSRange(),
                  WorkbenchText.equal(WorkbenchText.snapshot(next.string), preview.text) else { return }
            next.setSelectedRanges(ranges, affinity: affinity, stillSelecting: false)
            guard wasFirstResponder else { return }
            let expected = ranges.map(\.rangeValue)
            ReviewTextPane.whenAttached(next) { [weak self, weak preview] view, window in
                guard let self, let preview, self.visiblePreview === preview, self.view === view,
                      !view.hasMarkedText(), view.selectedRanges.map(\.rangeValue) == expected,
                      window.firstResponder == nil || window.firstResponder === window else { return }
                window.makeFirstResponder(view)
            }
        }
    }

    @MainActor
    final class Coordinator {
        var excluded = Set<Int>()
        var preview: DraftReview.Preview?
        var sessionID: UUID?
        var focusedRange: NSRange?
        var reveal: Int?
        var monospaced: Bool?
        private let marker = GapMarker()
        var isReference: Bool { marker.isReference }

        func requestReveal(_ range: NSRange?, offset: Int, in view: NSTextView, isReference: Bool) {
            marker.removeFromSuperview()
            marker.isReference = isReference
            if let scroll = view.enclosingScrollView as? ReviewScroll {
                scroll.pendingReveal = range.map { ($0, offset) }
                return
            }
            guard let range, let preview else { return }
            let awaitingWidth = view.bounds.width == 0
            ReviewTextPane.whenAttached(view) { [weak self, weak preview, reveal] view, _ in
                guard let self, let preview, self.preview === preview, self.reveal == reveal else { return }
                if awaitingWidth { self.alignTopInset(in: view) }
                self.show(range, offset: offset, in: view)
            }
        }

        // TextKit can consume part or all of the top margin when lines
        // reflow. Only correct it if the reader was already at the top.
        fileprivate func alignTopInset(in view: NSTextView) {
            if view.visibleRect.minY > 0, view.visibleRect.minY <= view.textContainerInset.height,
               view.selectedRanges.count == 1, view.selectedRange() == NSRange() {
                view.scroll(.zero)
            }
        }

        fileprivate func show(_ range: NSRange, offset: Int, in view: NSTextView) {
            marker.removeFromSuperview()
            guard let window = view.window else { return }
            let start = NSRange(location: range.location + min(offset, range.length), length: 0)
            NativeTextPane.reveal(start, in: view)
            // Accepted deletions and declined insertions have no glyph to
            // underline. Mark the boundary without inserting text.
            guard range.length == 0 else { return }
            positionMarker(at: start, in: view, window: window)
            view.addSubview(marker)
        }

        fileprivate var visibleGap: NSRange? {
            guard !marker.isHidden, let view = marker.superview,
                  view.visibleRect.intersects(marker.frame) else { return nil }
            return focusedRange
        }

        // With non-contiguous layout even a normal scroll can change the
        // estimated height of earlier lines. Follow the visible text only.
        fileprivate func updateMarker() {
            guard let view = marker.superview as? NSTextView, let window = view.window,
                  let range = focusedRange, range.length == 0, let manager = view.layoutManager,
                  let container = view.textContainer else { return }
            let origin = view.textContainerOrigin
            let area = view.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
            guard !area.isEmpty, container.size.width > 2 * container.lineFragmentPadding else { return }
            let glyphs = manager.glyphRange(forBoundingRectWithoutAdditionalLayout: area, in: container)
            guard glyphs.location != NSNotFound, glyphs.length > 0 || view.textStorage?.length == 0 else {
                marker.isHidden = true
                return
            }
            let visible = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            guard range.location >= visible.location, range.location <= NSMaxRange(visible) else {
                marker.isHidden = true
                return
            }
            positionMarker(at: range, in: view, window: window)
        }

        private func positionMarker(at start: NSRange, in view: NSTextView, window: NSWindow) {
            let rect = view.firstRect(forCharacterRange: start, actualRange: nil)
            // An insertion just outside the visible text can return .zero.
            guard rect.height > 0 else { marker.isHidden = true; return }
            marker.isHidden = false
            let local = view.convert(window.convertFromScreen(rect), from: nil)
            // The adjacent final editor already has a live insertion point.
            marker.frame = marker.isReference
                ? NSRect(x: local.minX - 4, y: local.maxY - 3, width: 8, height: 4)
                : NSRect(x: local.minX - 1, y: local.minY, width: 2, height: local.height)
        }
    }

    // A SwiftUI task may run before its text view belongs to a window.
    // Deliver once after mounting, without polling or retaining the editor.
    static func whenAttached(_ view: NSTextView,
                             perform action: @escaping @MainActor @Sendable (NSTextView, NSWindow) -> Void) {
        let deliver: @MainActor @Sendable () -> Void = { [weak view] in
            guard let view, let window = view.window else { return }
            action(view, window)
        }
        if view.window != nil {
            DispatchQueue.main.async(execute: deliver)
        } else {
            let listener = Attachment(frame: .zero)
            listener.deliver = deliver
            view.addSubview(listener)
        }
    }

    private final class Attachment: NSView {
        var deliver: (@MainActor @Sendable () -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, let deliver else { return }
            self.deliver = nil
            DispatchQueue.main.async { [weak self] in
                self?.removeFromSuperview()
                deliver()
            }
        }
    }

    private final class GapMarker: NSView {
        var isReference = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.controlAccentColor.setFill()
            guard isReference else { bounds.fill(); return }
            let pointer = NSBezierPath()
            pointer.move(to: .zero)
            pointer.line(to: NSPoint(x: bounds.midX, y: bounds.maxY))
            pointer.line(to: NSPoint(x: bounds.maxX, y: 0))
            pointer.close()
            pointer.fill()
        }
    }

    // TextKit can invalidate the preceding paragraph if it receives temporary
    // attributes before its text container has a usable width.
    final class ReviewScroll: NSScrollView {
        fileprivate var pending: ReviewTextPane?
        fileprivate var pendingReveal: (range: NSRange, offset: Int)?
        fileprivate weak var coordinator: Coordinator?

        private var updating = false
        private var preserveTop = false

        private func renderIfReady() {
            guard !updating, pending != nil || pendingReveal != nil || preserveTop, let coordinator,
                  let field = documentView as? NSTextView, let container = field.textContainer,
                  container.size.width > 2 * container.lineFragmentPadding else { return }
            updating = true
            defer { updating = false }
            if let pending {
                self.pending = nil
                pending.apply(to: self, coordinator: coordinator)
            }
            if preserveTop {
                preserveTop = false
                coordinator.alignTopInset(in: field)
            }
            // A detached host can already read the preview. Only scrolling
            // and placement of the gap marker need a window.
            if let pendingReveal, field.window != nil, contentView.bounds.height > 0 {
                self.pendingReveal = nil
                coordinator.show(pendingReveal.range, offset: pendingReveal.offset, in: field)
            }
        }

        override func setFrameSize(_ newSize: NSSize) {
            // A gap is a view, so it cannot follow a reflow by itself.
            // Keep it in view only if the reader was still looking at it.
            if newSize != frame.size, pendingReveal == nil, let coordinator {
                if let gap = coordinator.visibleGap {
                    pendingReveal = (gap, 0)
                } else if !contentView.bounds.isEmpty, contentView.bounds.minY == 0 {
                    preserveTop = true
                }
            }
            super.setFrameSize(newSize)
        }

        override func reflectScrolledClipView(_ clipView: NSClipView) {
            super.reflectScrolledClipView(clipView)
            // Storage changes and placement can reflect the same clip again.
            guard !updating, pending == nil, pendingReveal == nil, let coordinator else { return }
            updating = true
            defer { updating = false }
            coordinator.updateMarker()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil, pending != nil || pendingReveal != nil { needsLayout = true }
        }

        override func layout() {
            super.layout()
            renderIfReady()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> ReviewScroll {
        let scroll = NativeTextPane.makeScrollView(ReviewScroll(frame: .zero))
        NativeTextPane(text: "", monospaced: monospaced, label: label, pointSize: 14).apply(to: scroll)
        return scroll
    }

    func updateNSView(_ scroll: ReviewScroll, context: Context) {
        scroll.coordinator = context.coordinator
        scroll.pending = self
        // SwiftUI can deliver a new focus and size in the same update.
        // Resolve geometry after the scroll view has tiled its clip view.
        scroll.needsLayout = true
    }

    static func dismantleNSView(_ scroll: ReviewScroll, coordinator: Coordinator) {
        scroll.pending = nil
        scroll.pendingReveal = nil
        scroll.coordinator = nil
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
              // Range(_:in:) can accept positions inside a newly joined character.
              // Let the full redraw revalidate the reader's selection in this case.
              String.Index(after.lowerBound, within: preview.text) != nil,
              String.Index(after.upperBound, within: preview.text) != nil,
              old.text[..<before.lowerBound].utf8.elementsEqual(preview.text[..<after.lowerBound].utf8),
              old.text[before.upperBound...].utf8.elementsEqual(preview.text[after.upperBound...].utf8)
        else { return false }
        storage.replaceCharacters(in: range, with: String(preview.text[after]))
        if next.length > 0, excluded.contains(index) {
            manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: next)
        }
        return true
    }

    // TextKit can collapse all selections if even one intersects an edit.
    // Keep each unchanged passage independently within the same review.
    private func preservedSelection(in view: NSTextView, from coordinator: Coordinator) -> [NSValue]? {
        guard let sessionID, sessionID == coordinator.sessionID, let old = coordinator.preview,
              view.selectedRange().length > 0, !view.hasMarkedText() else { return nil }
        let changes = coordinator.excluded.symmetricDifference(excluded)
        guard old.ranges.count == preview.ranges.count, changes.allSatisfy(old.ranges.indices.contains) else { return nil }
        let updated = view.selectedRanges.compactMap { value -> NSValue? in
            let selection = value.rangeValue
            guard selection.length > 0, let before = Range(selection, in: old.text) else { return nil }
            var shifted = selection
            for i in changes {
                let edit = old.ranges[i]
                if NSMaxRange(edit) <= selection.location {
                    shifted.location += preview.ranges[i].length - edit.length
                } else if edit.location < NSMaxRange(selection) {
                    return nil
                }
            }
            guard let after = Range(shifted, in: preview.text),
                  String.Index(after.lowerBound, within: preview.text) != nil,
                  String.Index(after.upperBound, within: preview.text) != nil,
                  old.text[before].utf8.elementsEqual(preview.text[after].utf8) else { return nil }
            return NSValue(range: shifted)
        }
        return updated.isEmpty ? nil : updated
    }

    func apply(to scroll: NSScrollView, coordinator: Coordinator) {
        guard let view = scroll.documentView as? NSTextView,
              let manager = view.layoutManager, let storage = view.textStorage else { return }
        let sameRole = coordinator.isReference == isReference
        let changed = coordinator.preview !== preview || coordinator.monospaced != monospaced
            || sessionID != coordinator.sessionID || !sameRole
        guard changed || coordinator.reveal != reveal else { return }

        if let old = coordinator.focusedRange, old.length > 0 {
            manager.removeTemporaryAttribute(.underlineStyle, forCharacterRange: old)
            manager.removeTemporaryAttribute(.underlineColor, forCharacterRange: old)
        }
        if changed {
            // A fresh comparison may start with the previous preview or a
            // longer version of it. Neither should inherit the old selection.
            if sessionID != coordinator.sessionID, coordinator.preview != nil,
               !view.hasMarkedText(), view.selectedRange() != NSRange() {
                view.setSelectedRange(NSRange())
            }
            // For an incremental edit TextKit already handles a single
            // selection. Snapshot multiple ranges before changing the storage.
            let multiple = view.selectedRange().length > 0 && view.selectedRanges.count > 1
            var selection = multiple ? preservedSelection(in: view, from: coordinator) : nil
            let affinity = view.selectionAffinity
            let incremental = sameRole && sessionID == coordinator.sessionID
                && replaceOneEdit(in: storage, manager: manager, coordinator: coordinator)
            if !incremental {
                if !multiple { selection = preservedSelection(in: view, from: coordinator) }
                manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: NSRange(location: 0, length: storage.length))
                NativeTextPane(text: preview.text, monospaced: monospaced, label: label, pointSize: 14)
                    .apply(to: scroll)
            }
            if let selection, view.selectedRanges != selection || view.selectionAffinity != affinity {
                view.setSelectedRanges(selection, affinity: affinity, stillSelecting: false)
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
            readingSelection?.attach(view, preview: preview)
            coordinator.excluded = excluded
            coordinator.preview = preview
            coordinator.sessionID = sessionID
            coordinator.monospaced = monospaced
        }

        let range = focus.flatMap { preview.ranges.indices.contains($0) ? preview.ranges[$0] : nil }
        if let range, range.length > 0 {
            manager.addTemporaryAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, forCharacterRange: range)
            manager.addTemporaryAttribute(.underlineColor, value: NSColor.controlAccentColor, forCharacterRange: range)
        }
        coordinator.focusedRange = range
        coordinator.reveal = reveal
        coordinator.requestReveal(range, offset: focusOffset, in: view, isReference: isReference)
    }
}
