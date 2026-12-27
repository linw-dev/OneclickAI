import AppKit
import SwiftUI

/// A pending local JSON preview must expose no previous text. Keep at most
/// one inactive, detached result until the next preview arrives or fails.
struct JSONPreviewPane: NSViewRepresentable {
    @NativeTextPane.ExactText var text: String
    let label: String

    func makeNSView(context: Context) -> Surface { Surface() }
    func updateNSView(_ surface: Surface, context: Context) { surface.display(text, label: label) }
    static func dismantleNSView(_ surface: Surface, coordinator: Void) { surface.clear() }

    @MainActor
    final class Surface: NSView {
        private var previous: NSScrollView?
        private var rendered: String?
        private var pendingSelection: NSRange?

        func clear() {
            previous?.removeFromSuperview()
            previous = nil
            rendered = nil
            pendingSelection = nil
        }

        func display(_ text: String, label: String) {
            if let previous, previous.superview === self {
                if let rendered, WorkbenchText.equal(rendered, text) {
                    (previous.documentView as? NSTextView)?.setAccessibilityLabel(label)
                    return
                }
                if let range = reusableSelection(previous) {
                    pendingSelection = range
                    previous.removeFromSuperview()
                } else { clear() }
            }
            guard !text.isEmpty else { return }

            // Build a canonical native document without laying it out. A
            // different fallback font anywhere must select this fresh view.
            func makeDocument() -> NSScrollView {
                let document = Self.makeResultView()
                document.frame = bounds
                document.autoresizingMask = [.width, .height]
                NativeTextPane(text: text, monospaced: true, label: label).apply(to: document)
                return document
            }
            let next = makeDocument()
            let chosen: NSScrollView
            // A queued selection or scroll can still reach a detached pane.
            // Recheck all its state immediately before changing the storage.
            if let previous, let rendered, let pendingSelection, previous.frame.size == bounds.size,
               reusableSelection(previous) == pendingSelection,
               let updated = Self.update(previous, from: rendered, to: text, comparing: next, fallback: makeDocument) {
                (updated.documentView as? NSTextView)?.setAccessibilityLabel(label)
                chosen = updated
            } else {
                chosen = next
            }
            pendingSelection = nil
            previous = chosen
            rendered = text
            addSubview(chosen)
        }

        // Set fixed spacing before loading monospaced JSON. Explicit zero
        // kerning avoids pair adjustments across long fallback-font runs.
        private static func makeResultView() -> NSScrollView {
            let scroll = NativeTextPane.makeScrollView()
            (scroll.documentView as? NSTextView)?.typingAttributes[.kern] = 0
            return scroll
        }

        private func reusableSelection(_ scroll: NSScrollView) -> NSRange? {
            // Keep at most one document during the next debounce. An input
            // with deep nesting can expand into many MiB of indentation.
            guard let rendered, rendered.utf8.count <= 512 * 1_024,
                  let view = scroll.documentView as? NSTextView, let storage = view.textStorage,
                  let manager = view.layoutManager, view.isSelectable, !view.isEditable, !view.hasMarkedText(),
                  !scroll.isFindBarVisible, window?.firstResponder !== view, view.window?.firstResponder !== view,
                  view.visibleRect.origin == .zero, scroll.contentView.bounds.origin == .zero,
                  view.selectedRanges.count == 1 else { return nil }
            let range = view.selectedRange()
            guard range == NSRange() || (range.length > 0 && Range(range, in: rendered) != nil) else { return nil }
            // A fresh pane usually needs only the visible paragraphs. Reuse
            // matters when TextKit already laid out a long range near the end.
            let laid = manager.firstUnlaidCharacterIndex()
            // Once the final paragraphs were measured, TextKit remembers
            // their height after scrolling back to the top. A new jump can
            // land a line below the position in a newly mounted document.
            guard laid >= 32_768 && laid >= storage.length - 8_192 && laid < storage.length else { return nil }
            return range
        }

        private static func update(
            _ previous: NSScrollView, from source: String, to result: String, comparing next: NSScrollView,
            fallback: () -> NSScrollView
        ) -> NSScrollView? {
            guard previous.superview == nil, var view = previous.documentView as? NSTextView,
                  view.window == nil, let storage = view.textStorage, let manager = view.layoutManager,
                  let expected = (next.documentView as? NSTextView)?.textStorage,
                  let change = change(from: source, to: result),
                  WorkbenchText.equal(WorkbenchText.snapshot(view.string), source) else { return nil }
            // Layout-only highlights are absent from NSTextStorage. Reject
            // them even when their range is outside the current viewport.
            let all = NSRange(location: 0, length: storage.length)
            var span = NSRange()
            let temporary = manager.temporaryAttributes(atCharacterIndex: 0, longestEffectiveRange: &span, in: all)
            guard temporary.isEmpty, span == all else { return nil }
            // Only ASCII has one UTF-8 byte per UTF-16 code unit.
            let ascii = source.utf8.count == storage.length
            // Whitespace-only source edits can leave the formatted bytes
            // unchanged. Move the intact layout to the new result view,
            // keeping queued commands on the detached view's private copy.
            if !ascii, change.range.length == 0, change.text.isEmpty, WorkbenchText.equal(source, result) {
                guard view.selectedRange() == NSRange(), !view.allowsUndo,
                      view.undoManager?.canUndo != true, view.undoManager?.canRedo != true,
                      !view.isContinuousSpellCheckingEnabled, !view.isGrammarCheckingEnabled,
                      !view.isAutomaticSpellingCorrectionEnabled,
                      let fresh = next.documentView as? NSTextView, let other = fresh.layoutManager,
                      manager.delegate === other.delegate, storage.delegate == nil,
                      manager.showsInvisibleCharacters == other.showsInvisibleCharacters,
                      manager.showsControlCharacters == other.showsControlCharacters,
                      manager.usesFontLeading == other.usesFontLeading,
                      manager.usesDefaultHyphenation == other.usesDefaultHyphenation,
                      manager.allowsNonContiguousLayout == other.allowsNonContiguousLayout,
                      manager.backgroundLayoutEnabled == other.backgroundLayoutEnabled,
                      view.textContainerInset == fresh.textContainerInset,
                      view.textContainer?.lineFragmentPadding == fresh.textContainer?.lineFragmentPadding else { return nil }
                // A failed postcondition can leave both views attached to
                // different text containers. Discard both in that case.
                return transferLayout(from: view, to: next) ?? fallback()
            }
            guard ascii || canKeepLayout(manager, for: change.range) else { return nil }
            let pane: NSScrollView
            if view.selectedRange().length > 0 {
                guard let replacement = replaceSelected(previous, view, source),
                      let fresh = replacement.documentView as? NSTextView else { return nil }
                pane = replacement
                view = fresh
            } else {
                pane = previous
            }
            let inLayout = manager.firstUnlaidCharacterIndex() > change.range.location
            if change.range.length > 0 || !change.text.isEmpty {
                var attributes = view.typingAttributes
                attributes[.font] = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
                attributes[.paragraphStyle] = view.defaultParagraphStyle
                attributes[.kern] = 0
                let inserted = NSAttributedString(string: change.text, attributes: attributes)
                storage.replaceCharacters(in: change.range, with: inserted)
            }
            expected.ensureAttributesAreFixed(in: NSRange(location: 0, length: expected.length))
            guard WorkbenchText.equal(WorkbenchText.snapshot(view.string), result), storage.isEqual(to: expected) else {
                return nil
            }
            // Retain only a complete paragraph estimate. Leaving an edited
            // tail unmeasured shifts the scrollbar on the first jump.
            if inLayout, storage.length > 0 {
                let start = min(change.range.location, storage.length - 1)
                manager.ensureLayout(forCharacterRange: NSRange(location: start, length: 1))
            }
            return pane
        }

        // A bidirectional run in the measured text can make TextKit reflow
        // the whole paragraph. Rebuild if the edited range is unmeasured. Read
        // only existing glyphs, since later paragraphs can still be unlaid.
        private static func canKeepLayout(_ manager: NSLayoutManager, for range: NSRange) -> Bool {
            let laid = manager.firstUnlaidCharacterIndex()
            guard range.location < laid, NSMaxRange(range) <= laid else { return false }
            let end = manager.firstUnlaidGlyphIndex()
            guard end > 0, end != NSNotFound else { return false }
            var levels = [UInt8](repeating: 0, count: min(end, 2_048))
            for start in stride(from: 0, to: end, by: levels.count) {
                let span = NSRange(location: start, length: min(end - start, levels.count))
                let read = manager.getGlyphs(in: span, glyphs: nil, properties: nil,
                                             characterIndexes: nil, bidiLevels: &levels)
                guard read == span.length, levels.prefix(read).allSatisfy({ $0 == 0 }) else { return false }
            }
            return true
        }

        // A selected view can receive a late command even after detachment.
        // Swap the views while both TextKit stacks contain the old text.
        // The original view keeps its selection on a private copy. Only
        // the new view receives the incremental update to the old layout.
        private static func replaceSelected(_ scroll: NSScrollView, _ old: NSTextView,
                                            _ source: String) -> NSScrollView? {
            let replacement = makeResultView()
            replacement.frame = scroll.frame
            replacement.autoresizingMask = scroll.autoresizingMask
            NativeTextPane(text: source, monospaced: true).apply(to: replacement)
            return transferLayout(from: old, to: replacement)
        }

        private static func transferLayout(from old: NSTextView, to replacement: NSScrollView) -> NSScrollView? {
            guard let fresh = replacement.documentView as? NSTextView,
                  let measured = old.textContainer, let copy = fresh.textContainer,
                  measured.textView === old, copy.textView === fresh,
                  let oldStorage = old.textStorage, let newStorage = fresh.textStorage,
                  let manager = old.layoutManager, let other = fresh.layoutManager,
                  old.window == nil, fresh.window == nil, old.delegate == nil,
                  manager.textContainers.count == 1, other.textContainers.count == 1,
                  oldStorage.layoutManagers.count == 1, newStorage.layoutManagers.count == 1,
                  measured.size == copy.size else { return nil }
            // Updating the replacement range can erase a permanent style.
            // Check the retired document against its copy before the swap.
            newStorage.ensureAttributesAreFixed(in: NSRange(location: 0, length: newStorage.length))
            guard oldStorage.isEqual(to: newStorage) else { return nil }
            let selected = old.selectedRange()
            fresh.frame = old.frame
            // Keep both networks alive while neither has a text view.
            return withExtendedLifetime((oldStorage, newStorage, manager, other)) {
                measured.textView = nil
                copy.textView = nil
                measured.textView = fresh
                copy.textView = old
                guard manager.firstTextView === fresh, other.firstTextView === old,
                      fresh.textStorage === oldStorage, old.textStorage === newStorage,
                      fresh.selectedRange() == NSRange(), old.selectedRange() == selected else { return nil }
                return replacement
            }
        }

        // In a non-ASCII edit, punctuation and direction changes can
        // shift line breaks or glyph levels far from the replacement.
        private static let nonlocalText = try? NSRegularExpression(
            pattern: #"[\p{Bidi_Control}\p{bc=R}\p{bc=AL}\p{bc=AN}\p{P}]"#
        )

        private static func isLocal(_ span: Substring) -> Bool {
            guard !span.contains(where: \.isNewline) else { return false }
            if span.utf8.allSatisfy({ $0 < 128 }) { return true }
            guard let nonlocalText else { return false }
            let range = NSRange(location: 0, length: span.utf16.count)
            return nonlocalText.firstMatch(in: String(span), range: range) == nil
        }

        // Keep the quick tail check. TextKit reflows a long paragraph from
        // the edit onward. For an earlier, tiny edit, preserve at least
        // 16 KiB and one eighth of the text before paying to compare it all.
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
                        start = max(16_384, count / 8)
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
                  isLocal(source[old]), isLocal(result[new]) else { return nil }
            return (NSRange(old, in: source), String(result[new]))
        }
    }
}
