import AppKit
import SwiftUI

/// TextKit only needs to lay out visible paragraphs. Keep a real NSTextView for
/// editing, native Find, undo and selections in large results.
struct NativeTextPane: NSViewRepresentable {
    static let largeResultThreshold = 32_768

    // Swift String equality can hide a change of Unicode representation
    // from SwiftUI even though the editor needs the new UTF-16 positions.
    @propertyWrapper
    struct ExactText: Equatable {
        let wrappedValue: String

        static func == (lhs: Self, rhs: Self) -> Bool {
            WorkbenchText.equal(lhs.wrappedValue, rhs.wrappedValue)
        }
    }

    @ExactText var text: String
    let monospaced: Bool
    var label: String = tr("结果")
    var pointSize: CGFloat = 15
    var inset = NSSize(width: 13, height: 16)
    var editor: Editor?
    var onEdit: ((String) -> Void)?

    @MainActor
    final class Editor {
        weak var view: NSTextView? {
            willSet {
                // A replacement can mount before the old pane is dismantled.
                if let view, let newValue, view !== newValue { prepareForRemoval() }
            }
        }
        fileprivate var position: ReadingPosition?
        private var navigationRevision: UInt64 = 0

        // SwiftUI may replay a value from before the last keystroke while
        // removing a pane. Take its position before resigning first responder.
        func prepareForRemoval() {
            guard let view, let coordinator = view.delegate as? Coordinator,
                  coordinator.editor === self, !coordinator.leaving else { return }
            coordinator.leaving = true
            // A pending JSON format or restore already describes the next
            // draft. Otherwise keep the passage from an unseen intermediate view.
            if position == nil {
                position = coordinator.pendingPosition?() ?? ReadingPosition(view, text: coordinator.rendered)
            }
        }

        // A quick switch back can keep the same native pane and undo stack.
        // Never let its old selection override the reader's next move.
        func cancelRemoval() {
            guard let view, let coordinator = view.delegate as? Coordinator,
                  coordinator.editor === self, coordinator.leaving else { return }
            coordinator.leaving = false
            guard let position, let current = coordinator.rendered,
                  position.matches(current, in: view) else { return }
            self.position = nil
            if view.selectedRanges != position.ranges || view.selectionAffinity != position.affinity {
                position.restore(in: view, coordinator: coordinator)
            }
        }

        func discardFinalCopy() {
            // The previous view can still be waiting for SwiftUI to
            // dismantle it. Don't save another bookmark when it leaves.
            position = nil
            view = nil
        }

        // Compare removes this view. Share its immutable draft until the next
        // mount so we can verify UTF-16 ranges without keeping TextKit alive.
        @MainActor
        struct ReadingPosition {
            let text: String
            let ranges: [NSValue]
            let affinity: NSSelectionAffinity
            let anchor: NSRange

            init?(_ view: NSTextView, text: String?) {
                guard let text, !text.isEmpty, !view.hasMarkedText() else { return nil }
                let rect = view.visibleRect
                let selected = view.selectedRanges
                guard rect.minY > 0 || selected.count > 1 || view.selectedRange() != NSRange() else { return nil }
                self.text = text
                ranges = selected
                affinity = view.selectionAffinity

                // Non-contiguous layout estimates the total document height.
                // Track visible text instead of a y offset into that estimate.
                guard !rect.isEmpty, let manager = view.layoutManager, let container = view.textContainer else {
                    anchor = view.selectedRange()
                    return
                }
                let area = rect.offsetBy(dx: -view.textContainerOrigin.x, dy: -view.textContainerOrigin.y)
                let glyphs = manager.glyphRange(forBoundingRectWithoutAdditionalLayout: area, in: container)
                guard glyphs.length > 0 else {
                    anchor = view.selectedRange()
                    return
                }
                let visible = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                anchor = selected.lazy.map(\.rangeValue).first {
                    $0.location >= visible.location && NSMaxRange($0) <= NSMaxRange(visible)
                } ?? NSRange(location: view.characterIndexForInsertion(at: NSPoint(x: rect.midX, y: rect.midY)), length: 0)
            }

            fileprivate init?(formatting old: Self, as output: String) {
                let points = old.ranges.map(\.rangeValue) + [old.anchor]
                guard let mapped = JSONSelection.formatted(points, from: old.text, to: output),
                      let anchor = mapped.last else { return nil }
                text = output
                // Separate selections of deleted whitespace may collapse to
                // the same insertion point. Pass each point to TextKit once.
                var projected = [NSValue]()
                for range in mapped.dropLast() where projected.last?.rangeValue != range {
                    projected.append(NSValue(range: range))
                }
                ranges = projected
                affinity = old.affinity
                self.anchor = anchor
            }

            func matches(_ draft: String, in view: NSTextView) -> Bool {
                guard WorkbenchText.equal(text, draft), let length = view.textStorage?.length else { return false }
                return ranges.allSatisfy { NSMaxRange($0.rangeValue) <= length }
            }

            func restore(in view: NSTextView, coordinator: Coordinator) {
                let navigation = coordinator.editor?.navigationRevision
                view.setSelectedRanges(ranges, affinity: affinity, stillSelecting: false)
                let currentPosition: @MainActor @Sendable () -> Self? = { [weak view, weak coordinator] in
                    guard let view, let coordinator, coordinator.editor?.view === view,
                          coordinator.editor?.navigationRevision == navigation,
                          !view.hasMarkedText(), view.selectedRanges == ranges,
                          let current = coordinator.rendered, WorkbenchText.equal(current, text),
                          NSMaxRange(anchor) <= (view.textStorage?.length ?? 0) else { return nil }
                    return self
                }
                let restore: @MainActor @Sendable () -> Void = { [weak view] in
                    guard let view, let position = currentPosition() else { return }
                    NativeTextPane.reveal(position.anchor, in: view)
                }
                if NativeTextPane.hasViewport(view) {
                    restore()
                } else if let scroll = view.enclosingScrollView as? ReadingScroll {
                    coordinator.pendingPosition = currentPosition
                    scroll.needsLayout = true
                } else {
                    DispatchQueue.main.async(execute: restore)
                }
            }
        }

        /// The model keeps the original bookmark with its one-step restore
        /// command. The next native update can consume the mapped one once.
        func prepareReplacement(remembering input: String?, formattingAs output: String?) -> ReadingPosition? {
            let pending = position
            position = nil
            guard let input else { return nil }
            let saved: ReadingPosition
            // Compare removes the input pane. A bookmark can already refer
            // to the formatted draft even before its first layout.
            if let pending, WorkbenchText.equal(pending.text, input) {
                saved = pending
            } else {
                guard let view, view.isEditable, let current = ReadingPosition(view, text: input),
                      WorkbenchText.equal(WorkbenchText.snapshot(view.string), input) else { return nil }
                saved = current
            }
            // A hand-edited draft can diverge arbitrarily from its input.
            // Only project ranges into the exact result of formatting JSON.
            if let output { position = ReadingPosition(formatting: saved, as: output) }
            return saved
        }

        func prepareRestore(_ saved: ReadingPosition?) {
            position = saved
        }

        var isComposing: Bool {
            view?.hasMarkedText() == true || (view?.delegate as? Coordinator)?.pendingClear != nil
        }
        var replacingAll: Bool { (view?.delegate as? Coordinator)?.replacingAll == true }
        var replacingAllDirectly: Bool { (view?.delegate as? Coordinator)?.replacingAllDirectly == true }

        /// Route programmatic insertions through the native undo manager.
        @discardableResult
        func insert(_ token: String, in source: String, replacing range: (NSRange) -> NSRange?) -> Bool {
            guard let view, view.isEditable, !view.hasMarkedText(),
                  WorkbenchText.equal(WorkbenchText.snapshot(view.string), source), let target = range(view.selectedRange()),
                  target.location != NSNotFound, Range(target, in: source) != nil else { return false }
            focus()
            view.breakUndoCoalescing()
            view.insertText(token, replacementRange: target)
            view.breakUndoCoalescing()
            view.scrollRangeToVisible(view.selectedRange())
            return true
        }

        /// A syntax fix is a single undoable edit. Revalidate the highlighted
        /// byte and the live editor contents even after the parser succeeds.
        @discardableResult
        func removeComma(at range: NSRange, in source: String) -> Bool {
            guard range.length == 1, let index = Range(range, in: source), source[index] == "," else { return false }
            return insert("", in: source) { _ in range }
        }

        func focus(selecting range: NSRange? = nil) {
            guard let view else { return }
            view.window?.makeFirstResponder(view)
            guard let range, range.location != NSNotFound,
                  NSMaxRange(range) <= (view.textStorage?.length ?? 0) else { return }
            // An explicit jump wins even when it reselects the saved range.
            navigationRevision &+= 1
            view.setSelectedRange(range)
            if range.location == 0 {
                // The first glyph can be visible while the top inset is clipped.
                view.scroll(.zero)
            } else {
                NativeTextPane.reveal(range, in: view)
            }
            if view.window?.isVisible == true, range.length > 0 { view.showFindIndicator(for: range) }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        weak var editor: Editor?
        fileprivate var leaving = false
        var rendered: String?
        var onEdit: ((String) -> Void)?
        // Revalidate the draft, selection and navigation at delivery or handoff.
        fileprivate var pendingPosition: (@MainActor () -> Editor.ReadingPosition?)?
        let undo = UndoManager()

        func undoManager(for view: NSTextView) -> UndoManager? { undo }

        private(set) var replacingAll = false
        private var directReplacement = false
        var replacingAllDirectly: Bool { replacingAll && directReplacement }
        private(set) var pendingClear: UUID?

        fileprivate func cancelPendingClear() {
            guard pendingClear != nil else { return }
            pendingClear = nil
            replacingAll = false
        }

        // TextKit keeps attributed copies of replaced documents for undo.
        // Budget only runs of large, whole-document replacements. A single
        // paste and ordinary typing keep the default unlimited undo depth.
        private var replacementSizes = [Int]()
        private var replacedBytes = 0

        func resetReplacementHistory() {
            replacementSizes.removeAll(keepingCapacity: true)
            replacedBytes = 0
            if undo.levelsOfUndo != 0 { undo.levelsOfUndo = 0 }
        }

        private func updateUndoDepth() {
            guard !undo.isUndoing, !undo.isRedoing else { return }
            guard replacingAll, let bytes = rendered?.utf8.count, bytes >= 128 * 1_024 else {
                resetReplacementHistory()
                return
            }
            replacementSizes.append(bytes)
            replacedBytes += bytes
            // Use UTF-8 as an estimate, not as a bound on attributed storage.
            // Keep at least eight groups, even for very large documents.
            let target = 16 * 1_024 * 1_024
            guard undo.levelsOfUndo != 0 || (replacedBytes > target && replacementSizes.count > 8) else { return }
            while replacedBytes > target && replacementSizes.count > 8 {
                replacedBytes -= replacementSizes.removeFirst()
            }
            if undo.levelsOfUndo != replacementSizes.count { undo.levelsOfUndo = replacementSizes.count }
        }

        func textView(_ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?) -> Bool {
            guard !leaving else { return false }
            // An IME can commit a selection by removing all marked text,
            // then inserting the confirmed string into the now-empty view.
            replacingAll = range.location == 0 && range.length == view.textStorage?.length
                && replacementString != nil && (range.length > 0 || replacingAll)
            // An IME may replace the whole draft or clear it before committing.
            // Only a direct replacement of existing text starts a fresh review.
            directReplacement = replacingAll && range.length > 0 && !view.hasMarkedText()
                && !undo.isUndoing && !undo.isRedoing
            // Clearing marked text can remove a selection without a change
            // notification. unmarkText also clears before its final insert.
            // Let that insert win and keep actions blocked in the meantime.
            if replacementString?.isEmpty == true && view.hasMarkedText() {
                let token = UUID()
                pendingClear = token
                DispatchQueue.main.async { [weak self, weak view] in
                    guard let self, self.pendingClear == token else { return }
                    self.pendingClear = nil
                    guard let view, self.editor?.view === view, view.delegate === self,
                          !view.hasMarkedText() else { return }
                    defer { self.replacingAll = false }
                    let text = WorkbenchText.snapshot(view.string)
                    guard let previous = self.rendered, !WorkbenchText.equal(previous, text) else { return }
                    self.publish(text)
                }
            }
            return true
        }

        func textDidChange(_ notification: Notification) {
            defer { replacingAll = false }
            guard let view = notification.object as? NSTextView, !view.hasMarkedText() else { return }
            pendingClear = nil
            publish(WorkbenchText.snapshot(view.string))
        }

        private func publish(_ draft: String) {
            pendingPosition = nil
            // A late storage notification describes this view only. Remember
            // what to replace if SwiftUI reuses it, without editing the model.
            if !leaving { updateUndoDepth() }
            rendered = draft
            if !leaving { onEdit?(draft) }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = Self.makeScrollView()
        if let view = scroll.documentView as? NSTextView {
            view.delegate = context.coordinator
            context.coordinator.editor = editor
            editor?.view = view
        }
        return scroll
    }

    private static func hasViewport(_ view: NSTextView) -> Bool {
        guard view.window != nil, !view.visibleRect.isEmpty, let container = view.textContainer else { return false }
        return container.size.width > 2 * container.lineFragmentPadding
    }

    // SwiftUI may supply the draft before a window or usable width exists.
    // A main-queue turn can be too early to scroll or late enough to undo
    // the reader's first gesture. Consume the bookmark once the pane is ready.
    private final class ReadingScroll: NSScrollView {
        private var leftEndDuringResize = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { restoreIfReady() }
        }

        override func layout() {
            super.layout()
            restoreIfReady()
        }

        override func viewWillStartLiveResize() {
            super.viewWillStartLiveResize()
            leftEndDuringResize = false
        }

        // AppKit normally keeps the first visible line. Follow the end
        // if the reader was there throughout this drag. A wider viewport
        // can expose the last line even after a deliberate scroll up.
        override func resizeSubviews(withOldSize oldSize: NSSize) {
            let view = documentView as? NSTextView
            let atEnd = view?.window != nil && !contentView.bounds.isEmpty
                && contentView.bounds.minY > 0 && contentView.bounds.maxY == view?.bounds.maxY
            let live = window?.inLiveResize == true
            if live && !atEnd { leftEndDuringResize = true }
            super.resizeSubviews(withOldSize: oldSize)
            guard atEnd, !live || !leftEndDuringResize, let view, NativeTextPane.hasViewport(view),
                  let coordinator = view.delegate as? Coordinator, coordinator.pendingPosition == nil,
                  let editor = coordinator.editor, editor.view === view, !editor.isComposing else { return }
            view.scrollToEndOfDocument(nil)
            // A visible last glyph can still leave part of the bottom inset clipped.
            let clip = contentView.bounds
            if clip.maxY < view.bounds.maxY {
                view.scroll(NSPoint(x: clip.minX, y: view.bounds.maxY - clip.height))
            }
        }

        private func restoreIfReady() {
            guard let view = documentView as? NSTextView, let coordinator = view.delegate as? Coordinator,
                  let pending = coordinator.pendingPosition, NativeTextPane.hasViewport(view) else { return }
            coordinator.pendingPosition = nil
            if let position = pending() { NativeTextPane.reveal(position.anchor, in: view) }
        }
    }

    static func makeScrollView() -> NSScrollView {
        makeScrollView(ReadingScroll(frame: .zero))
    }

    static func makeScrollView<S: NSScrollView>(_ scroll: S) -> S {
        // This pane needs NSLayoutManager. Starting with TextKit 1 avoids
        // a deferred switch that can discard the first marked text.
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        let view = NSTextView(usingTextLayoutManager: false)
        view.autoresizingMask = [.width, .height]
        scroll.documentView = view
        view.isRichText = false
        view.importsGraphics = false
        view.isSelectable = true
        view.drawsBackground = false
        view.usesFindBar = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.textContainer?.widthTracksTextView = true
        if let manager = view.layoutManager {
            manager.allowsNonContiguousLayout = true
            if manager.delegate == nil { manager.delegate = TextPaneGlyphs.shared }
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 5
        view.defaultParagraphStyle = paragraph
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) { apply(to: scroll, coordinator: context.coordinator) }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        if let editor = coordinator.editor, let view = scroll.documentView as? NSTextView, editor.view === view {
            editor.prepareForRemoval()
            editor.view = nil
        }
        coordinator.cancelPendingClear()
        coordinator.pendingPosition = nil
        coordinator.editor = nil
        (scroll.documentView as? NSTextView)?.delegate = nil
        coordinator.undo.removeAllActions()
        coordinator.onEdit = nil
        coordinator.rendered = nil
    }

    // With noncontiguous layout, drawing the paragraphs around a jump
    // can move the target outside the viewport. Resolve that area now,
    // while the reader has not yet had a chance to scroll elsewhere.
    static func reveal(_ range: NSRange, in view: NSTextView) {
        view.scrollRangeToVisible(range)
        guard let manager = view.layoutManager, manager.hasNonContiguousLayout,
              let container = view.textContainer, !view.visibleRect.isEmpty else { return }
        let origin = view.textContainerOrigin
        let area = view.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        manager.ensureLayout(forBoundingRect: area, in: container)
        let glyphs = manager.glyphRange(forBoundingRectWithoutAdditionalLayout: area, in: container)
        guard glyphs.location != NSNotFound else { return }
        let visible = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        if !NSLocationInRange(range.location, visible) {
            view.scrollRangeToVisible(range)
        }
    }

    static func font(monospaced: Bool, size: CGFloat) -> NSFont {
        monospaced ? NSFont.monospacedSystemFont(ofSize: size, weight: .regular) : NSFont.systemFont(ofSize: size)
    }

    func apply(to scroll: NSScrollView, coordinator: Coordinator? = nil) {
        guard let view = scroll.documentView as? NSTextView, coordinator?.leaving != true else { return }
        let editable = editor != nil
        coordinator?.onEdit = onEdit
        let composing = view.hasMarkedText()
        if composing, let rendered = coordinator?.rendered, WorkbenchText.equal(rendered, text) { return }
        if view.isEditable != editable { view.isEditable = editable }
        if view.allowsUndo != editable { view.allowsUndo = editable }
        if view.textContainerInset != inset { view.textContainerInset = inset }
        view.setAccessibilityLabel(label)
        let font = Self.font(monospaced: monospaced, size: pointSize)
        // NSTextView.font reports the first run, which may use a CJK
        // or emoji fallback. Reapplying the base font restyles every run.
        let previous = coordinator?.rendered ?? WorkbenchText.snapshot(view.string)
        let changed = !WorkbenchText.equal(previous, text)
        let needsFont = view.typingAttributes[.font] as? NSFont != font
        // Setting the font can reflow an entire draft around the old caret.
        // For a large replacement, apply the new font only to incoming text.
        let deferFont = needsFont && changed && editable && !composing
            && previous.utf8.count >= Self.largeResultThreshold
        if needsFont && !deferFont { view.font = font }
        // At offset zero TextKit can apply the typed character's style to
        // the whole first paragraph. Seed the typing style even on an empty mount.
        if editable, !composing, coordinator?.rendered == nil, view.typingAttributes[.paragraphStyle] == nil {
            view.typingAttributes[.paragraphStyle] = view.defaultParagraphStyle
        }
        let position = editor?.view === view ? editor?.position : nil
        // Consume the bookmark on a new mount (even for an empty draft).
        // A refresh of the old text in an existing view can still precede
        // its promised replacement.
        if let position, coordinator?.rendered == nil || changed || WorkbenchText.equal(position.text, text) {
            editor?.position = nil
        }
        // A redraw while composing with an input method must not replace marked text.
        coordinator?.rendered = text
        guard changed else { return }
        coordinator?.pendingPosition = nil
        coordinator?.cancelPendingClear()

        func attributed(_ value: String) -> NSAttributedString {
            var attributes = view.typingAttributes
            attributes[.font] = font
            attributes[.paragraphStyle] = view.defaultParagraphStyle
            return NSAttributedString(string: value, attributes: attributes)
        }
        if !editable, !previous.isEmpty, text.utf8.count > previous.utf8.count,
           WorkbenchText.hasPrefix(text, prefix: previous), let storage = view.textStorage {
            // Only the last character can grow when more scalars arrive.
            // A selection ending inside it would copy just part of a glyph.
            let split = text.utf8.index(text.utf8.startIndex, offsetBy: previous.utf8.count)
            let suffix = String(decoding: text.utf8[split...], as: UTF8.self)
            let end = storage.length
            let affinity = view.selectionAffinity
            var selected = view.selectedRanges
            if let last = selected.last, NSMaxRange(last.rangeValue) == end,
               String.Index(split, within: text) == nil {
                selected.removeAll { NSMaxRange($0.rangeValue) == end }
                if selected.isEmpty {
                    let start = end - previous.suffix(1).utf16.count
                    selected = [NSValue(range: NSRange(location: start, length: 0))]
                }
            }
            // Plain replacement would inherit the last glyph's fallback face.
            storage.append(attributed(suffix))
            if !selected.isEmpty, view.selectedRanges != selected || view.selectionAffinity != affinity {
                view.setSelectedRanges(selected, affinity: affinity, stillSelecting: false)
            }
            return
        }
        // A paste, a tool example or a new result starts an independent draft.
        if editable {
            view.breakUndoCoalescing()
            coordinator?.undo.removeAllActions()
            coordinator?.resetReplacementHistory()
        }
        func resetPosition() {
            view.setSelectedRange(NSRange())
            // A text navigation command forces layout even when SwiftUI has
            // not yet given this pane a width. Move only the viewport.
            if scroll.contentView.bounds.origin != .zero { view.scroll(.zero) }
        }
        // Prevent TextKit from laying out a new draft around the old
        // selection. Replacing the text can move the caret again.
        if !previous.isEmpty, !composing { resetPosition() }

        // Inheriting the old first run's fallback and then resetting the font
        // can leave thousands of extra attribute runs on every subsequent edit.
        let replacingFallback = deferFont || view.font != font
        if replacingFallback, !text.isEmpty, !composing, let storage = view.textStorage {
            storage.setAttributedString(attributed(text))
        } else {
            view.string = text
            if replacingFallback { view.font = font }
        }
        // Replacing the storage can leave the previous insertion font behind.
        if deferFont, view.typingAttributes[.font] as? NSFont != font {
            var typing = view.typingAttributes
            typing[.font] = font
            view.typingAttributes = typing
        }
        if let coordinator, let position, position.matches(text, in: view) {
            position.restore(in: view, coordinator: coordinator)
        } else {
            resetPosition()
        }
    }
}

/// On a lazy layout pass, TextKit can split a UTF-16 surrogate pair across
/// glyph batches. Recover the two canonical inputs with TextKit's chosen font.
/// The typesetter still owns joining, line breaks and character positions.
@MainActor
private final class TextPaneGlyphs: NSObject, @preconcurrency NSLayoutManagerDelegate {
    static let shared = TextPaneGlyphs()

    func layoutManager(
        _ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
        properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>,
        font: NSFont, forGlyphRange range: NSRange
    ) -> Int {
        guard range.length > 0, let source = manager.textStorage?.mutableString else { return 0 }
        let last = range.length - 1

        // A batch can start on the second unit or end on the first. Only
        // inspect those edges, even when the document is several MiB long.
        func recover(_ index: Int, unit: Int) -> CGGlyph? {
            let start = characterIndexes[index] - unit
            guard start >= 0, start < source.length - 1 else { return nil }
            let lead = source.character(at: start)
            guard UTF16.isLeadSurrogate(lead) else { return nil }
            let trail = source.character(at: start + 1)
            guard UTF16.isTrailSurrogate(trail) else { return nil }
            var pair = [lead, trail]
            var mapped = [CGGlyph](repeating: 0, count: 2)
            guard CTFontGetGlyphsForCharacters(font, &pair, &mapped, 2), mapped[0] != 0 else { return nil }
            return mapped[unit]
        }

        let firstGlyph = recover(0, unit: 1)
        let lastGlyph = recover(last, unit: 0)
        guard firstGlyph != nil || lastGlyph != nil else { return 0 }

        var ids = Array(UnsafeBufferPointer(start: glyphs, count: range.length))
        var flags = Array(UnsafeBufferPointer(start: properties, count: range.length))
        if let firstGlyph {
            ids[0] = firstGlyph
            flags[0].remove(.null)
        }
        if let lastGlyph {
            ids[last] = lastGlyph
            flags[last].remove(.null)
        }
        manager.setGlyphs(&ids, properties: &flags, characterIndexes: characterIndexes, font: font, forGlyphRange: range)
        return range.length
    }
}
