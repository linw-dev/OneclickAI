import AppKit
import SwiftUI

/// A pending local JSON preview must expose no previous text. Keep at most
/// one inactive, detached result until the next preview arrives or fails.
struct JSONPreviewPane: NSViewRepresentable {
    let text: String
    let label: String

    func makeNSView(context: Context) -> Surface { Surface() }
    func updateNSView(_ surface: Surface, context: Context) { surface.display(text, label: label) }
    static func dismantleNSView(_ surface: Surface, coordinator: Void) { surface.clear() }

    @MainActor
    final class Surface: NSView {
        private var previous: NSScrollView?
        private var rendered: String?

        func clear() {
            previous?.removeFromSuperview()
            previous = nil
            rendered = nil
        }

        func display(_ text: String, label: String) {
            if let previous, previous.superview === self {
                if let rendered, WorkbenchText.equal(rendered, text) {
                    (previous.documentView as? NSTextView)?.setAccessibilityLabel(label)
                    return
                }
                if canReuse(previous) { previous.removeFromSuperview() }
                else { clear() }
            }
            guard !text.isEmpty else { return }

            // Build a canonical native document without laying it out. A
            // different fallback font anywhere must select this fresh view.
            let next = NativeTextPane.makeScrollView()
            next.frame = bounds
            next.autoresizingMask = [.width, .height]
            NativeTextPane(text: text, monospaced: true, label: label).apply(to: next)
            let chosen: NSScrollView
            // A queued selection or scroll can still reach a detached pane.
            // Recheck all its state immediately before changing the storage.
            if let previous, let rendered, previous.frame.size == bounds.size, canReuse(previous),
               Self.update(previous, from: rendered, to: text, comparing: next) {
                (previous.documentView as? NSTextView)?.setAccessibilityLabel(label)
                chosen = previous
            } else {
                chosen = next
            }
            previous = chosen
            rendered = text
            addSubview(chosen)
        }

        private func canReuse(_ scroll: NSScrollView) -> Bool {
            // Keep at most one document during the next debounce. An input
            // with deep nesting can expand into many MiB of indentation.
            guard let rendered, rendered.utf8.count <= 512 * 1_024,
                  let view = scroll.documentView as? NSTextView, let storage = view.textStorage,
                  let manager = view.layoutManager, !view.isEditable, !view.hasMarkedText(), !scroll.isFindBarVisible,
                  view.window?.firstResponder !== view, view.visibleRect.origin == .zero,
                  view.selectedRange() == NSRange(), view.selectedRanges.count == 1 else { return false }
            // A fresh pane usually needs only the visible paragraphs. Reuse
            // matters when TextKit already laid out a long range near the end.
            let laid = manager.firstUnlaidCharacterIndex()
            // Once the final paragraphs were measured, TextKit remembers
            // their height after scrolling back to the top. A new jump can
            // land a line below the position in a newly mounted document.
            return laid >= 32_768 && laid >= storage.length - 8_192 && laid < storage.length
        }

        private static func update(
            _ previous: NSScrollView, from source: String, to result: String, comparing next: NSScrollView
        ) -> Bool {
            guard previous.superview == nil, let view = previous.documentView as? NSTextView,
                  view.window == nil, let storage = view.textStorage, let manager = view.layoutManager,
                  let expected = (next.documentView as? NSTextView)?.textStorage,
                  let change = change(from: source, to: result),
                  WorkbenchText.equal(WorkbenchText.snapshot(view.string), source) else { return false }
            // Layout-only highlights are absent from NSTextStorage. Reject
            // them even when their range is outside the current viewport.
            let all = NSRange(location: 0, length: storage.length)
            var span = NSRange()
            let temporary = manager.temporaryAttributes(atCharacterIndex: 0, longestEffectiveRange: &span, in: all)
            guard temporary.isEmpty, span == all else { return false }
            let inLayout = manager.firstUnlaidCharacterIndex() > change.range.location
            if change.range.length > 0 || !change.text.isEmpty {
                var attributes = view.typingAttributes
                attributes[.font] = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
                attributes[.paragraphStyle] = view.defaultParagraphStyle
                let inserted = NSAttributedString(string: change.text, attributes: attributes)
                storage.replaceCharacters(in: change.range, with: inserted)
            }
            expected.ensureAttributesAreFixed(in: NSRange(location: 0, length: expected.length))
            guard WorkbenchText.equal(WorkbenchText.snapshot(view.string), result), storage.isEqual(to: expected) else {
                return false
            }
            // Retain only a complete paragraph estimate. Leaving an edited
            // tail unmeasured shifts the scrollbar on the first jump.
            if inLayout, storage.length > 0 {
                let start = min(change.range.location, storage.length - 1)
                manager.ensureLayout(forCharacterRange: NSRange(location: start, length: 1))
            }
            return true
        }

        // Keep the quick tail check. For an earlier, tiny edit in a long
        // paragraph, reuse only when at least the first third is unchanged.
        // Both edits still have to end at Character boundaries.
        private static func change(from before: String, to after: String) -> (range: NSRange, text: String)? {
            var source = before, result = after
            let shared = source.withUTF8 { a in
                result.withUTF8 { b -> (Int, Int)? in
                    let count = min(a.count, b.count)
                    var start = count - 8_192
                    guard start > 0, abs(a.count - b.count) <= 2_048,
                          let lhs = a.baseAddress, let rhs = b.baseAddress else { return nil }
                    let earlier = memcmp(lhs, rhs, start) != 0
                    if earlier {
                        start = count / 3
                        guard count >= 65_536, memcmp(lhs, rhs, start) == 0 else { return nil }
                    }
                    while start < count, a[start] == b[start] { start += 1 }
                    var end = 0
                    while start + end < count, a[a.count - end - 1] == b[b.count - end - 1] { end += 1 }
                    if earlier, max(a.count, b.count) - start - end > 128 { return nil }
                    return (start, end)
                }
            }
            guard let (prefix, suffix) = shared else { return nil }
            func range(in text: String) -> Range<String.Index>? {
                let first = text.utf8.index(text.startIndex, offsetBy: prefix)
                let last = text.utf8.index(text.endIndex, offsetBy: -suffix)
                guard let lower = String.Index(first, within: text), let upper = String.Index(last, within: text) else { return nil }
                return lower..<upper
            }
            guard let old = range(in: source), let new = range(in: result),
                  !source[old].contains(where: \.isNewline), !result[new].contains(where: \.isNewline) else { return nil }
            return (NSRange(old, in: source), String(result[new]))
        }
    }
}
