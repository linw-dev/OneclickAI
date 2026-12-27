import OneclickReview
import SwiftUI

/// A private, editable copy of one decision snapshot. Hand edits cannot be
/// mapped back to arbitrary review choices, so keep their undo stacks apart.
@MainActor
final class ReviewFinalCopy: ObservableObject {
    private(set) var editor = NativeTextPane.Editor()
    let original: DraftReview.Preview
    let revision: DraftReview.Preview
    let indices: Set<Int>
    let excluded: Set<Int>
    private let sessionID: UUID
    @Published var showOriginal = false
    let focus: Int?
    let offset: Int
    private let startingText: String
    let insertionPoint: NSRange

    @Published private(set) var text: String
    private(set) var version = 0

    init(_ session: DraftReviewSession) {
        let ids = Set(session.review.edits.indices)
        sessionID = session.id
        excluded = session.excluded
        indices = ids
        original = session.review.preview(rejecting: ids)
        revision = session.review.preview()
        focus = session.focus
        offset = session.focus.map { session.focusOffsets[$0] } ?? 0
        startingText = session.preview.text
        text = startingText
        // Show the current passage without preselecting words a keystroke
        // could erase. A mixed preview may join graphemes across an edit.
        let range = session.focus.map { session.preview.ranges[$0] } ?? NSRange()
        let target = String.Index(utf16Offset: range.location + min(offset, range.length), in: startingText)
        let caret = String.Index(target, within: startingText)
            ?? startingText.indices.last(where: { $0 < target }) ?? startingText.startIndex
        insertionPoint = NSRange(caret..<caret, in: startingText)
    }

    func belongs(to session: DraftReviewSession) -> Bool { sessionID == session.id }

    func matches(_ session: DraftReviewSession) -> Bool {
        belongs(to: session) && excluded == session.excluded
    }

    var hasChanges: Bool { !WorkbenchText.equal(text, startingText) }

    func edit(_ value: String) {
        guard !WorkbenchText.equal(text, value) else { return }
        version &+= 1
        text = value
    }

    // A queued command can target the previous text view or undo manager
    // even after another visit. Carry only immutable text and reading ranges.
    func pauseEditing() {
        let next = NativeTextPane.Editor()
        if let view = editor.view, !editor.isComposing,
           WorkbenchText.equal(WorkbenchText.snapshot(view.string), text) {
            next.prepareRestore(.init(view, text: text))
        }
        editor.discardFinalCopy()
        editor = next
    }

    // The saved edits form one earlier group. Isolate it even when a
    // new keystroke arrives before the run loop closes its current event.
    fileprivate func restoreHistory(in field: NSTextView, font: NSFont) {
        guard hasChanges, editor.view === field, let undo = field.undoManager,
              undo.groupingLevel == 0, !undo.canUndo, !undo.canRedo, !editor.isComposing,
              WorkbenchText.equal(WorkbenchText.snapshot(field.string), text) else { return }
        let groups = undo.groupsByEvent
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        Self.registerChange(in: field, replacing: text, with: startingText, font: font)
        undo.endUndoGrouping()
        undo.groupsByEvent = groups
    }

    private static func registerChange(in field: NSTextView, replacing expected: String,
                                       with text: String, font: NSFont) {
        let restore: @MainActor @Sendable () -> Void = { [weak field] in
            guard let view = field, let store = view.textStorage,
                  let coordinator = view.delegate as? NativeTextPane.Coordinator,
                  let editor = coordinator.editor, editor.view === view, !editor.isComposing,
                  WorkbenchText.equal(WorkbenchText.snapshot(view.string), expected) else { return }
            registerChange(in: view, replacing: text, with: expected, font: font)
            view.breakUndoCoalescing()
            // A plain replacement would inherit the previous first glyph's
            // fallback font or lose all paragraph styling in an empty view.
            var attributes = view.typingAttributes
            attributes[.font] = font
            attributes[.paragraphStyle] = view.defaultParagraphStyle
            store.setAttributedString(NSAttributedString(string: text, attributes: attributes))
            view.didChangeText()
        }
        // Older SDKs import this callback as @Sendable. The pane owns a
        // main-actor undo manager and must register redo before undo returns.
        field.undoManager?.registerUndo(withTarget: field) { _ in
            MainActor.assumeIsolated { restore() }
        }
    }

    // SwiftUI can keep the previous view or an alert action alive after
    // its last use. Drop the hand edits and native undo buffer explicitly.
    func discardChanges() {
        editor.discardFinalCopy()
        if hasChanges { edit(startingText) }
    }

    func canExport(liveText: String, composing: Bool, current: Bool, allowEmpty: Bool = false) -> Bool {
        current && !composing && (allowEmpty || !text.isEmpty) && WorkbenchText.equal(text, liveText)
    }
}

struct ReviewFinalEditor: View {
    @ObservedObject var draft: ReviewFinalCopy
    let monospaced: Bool
    let destination: String
    let replacesInput: Bool
    let isCurrent: () -> Bool
    let back: (_ discarding: Bool) -> Void
    var copyText: (String) -> Bool = { PasteboardManager.shared.copy($0) }
    var chooseSaveLocation: ReviewSave.Choose = ReviewSave.choose
    let use: (String) -> Void

    @ViewState private var waiting = false
    @StateObject private var saving = ReviewSave()
    @ViewState private var feedback = ResultCopyFeedback<Int>()
    @ViewState private var prompts = ReviewPrompts()

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 12) {
                Label(tr("微调成稿"), systemImage: "pencil").font(.title2.weight(.semibold))
                    .accessibilityHeading(.h1)
                Text(tr("返回审阅时保留手动修改。关闭前可保存副本、复制成稿或用作原文。"))
                    .font(.callout).foregroundStyle(Color.reviewContext)
            }
            HStack(alignment: .top, spacing: 14) {
                reference
                final
            }
            footer
        }
        .interactiveDismissDisabled()
        .resultCopyFeedback($feedback, revision: draft.version)
        .alert(tr("放弃对成稿的手动修改？"), isPresented: $prompts.confirmDiscard) {
            Button(tr("继续编辑"), role: .cancel) { if isCurrent() { draft.editor.focus() } }
            Button(tr("放弃修改"), role: .destructive) {
                if isCurrent(), !draft.editor.isComposing { back(true) }
            }
        } message: {
            Text(tr("返回后仍会保留所有审阅选择。"))
        }
        .alert(tr("无法复制到剪贴板，请重试。"), isPresented: $prompts.copyFailed) {
            Button(tr("好"), role: .cancel) {}
        }
    }

    private var reference: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("对照")).font(.headline)
                Spacer()
                Picker(tr("对照"), selection: $draft.showOriginal) {
                    Text(tr("原稿")).tag(true)
                    Text(tr("修订稿")).tag(false)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            .padding(.horizontal, 14).frame(height: 36)
            Divider()
            // This is a reference, not the active set of decisions. Show
            // the focused location without green acceptance highlights.
            ReviewTextPane(preview: draft.showOriginal ? draft.original : draft.revision,
                           excluded: draft.indices, focus: draft.focus, reveal: 0,
                           monospaced: monospaced, focusOffset: draft.offset,
                           label: draft.showOriginal ? tr("原稿") : tr("修订稿"), isReference: true)
        }
        .frame(width: 340)
        .reviewPanel()
    }

    private var final: some View {
        let size: CGFloat = 14
        return VStack(spacing: 0) {
            HStack {
                Text(tr("成稿")).font(.headline)
                Spacer()
                if waiting {
                    Label {
                        Text(tr("请先完成输入法选字，再重试"))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .font(.callout)
                } else if draft.text.isEmpty {
                    Text(tr("输入文字后可保存、复制或使用")).font(.callout)
                } else if draft.hasChanges {
                    Text(tr("已手动修改")).font(.callout)
                }
            }
            .padding(.horizontal, 14).frame(height: 36)
            Divider()
            NativeTextPane(text: draft.text, monospaced: monospaced, label: tr("成稿"),
                           pointSize: size, editor: draft.editor) { text in
                guard isCurrent() else { return }
                waiting = false
                draft.edit(text)
            }
            .onAppear {
                guard isCurrent(), let view = draft.editor.view else { return }
                draft.restoreHistory(in: view, font: NativeTextPane.font(monospaced: monospaced, size: size))
                ReviewTextPane.whenAttached(view) { field, window in
                    guard isCurrent(), draft.editor.view === field, !draft.editor.isComposing,
                          window.firstResponder == nil || window.firstResponder === window else { return }
                    let initial = draft.version == 0 && field.selectedRange() == NSRange()
                    draft.editor.focus(selecting: initial ? draft.insertionPoint : nil)
                }
            }
            ReviewSizeNotice(text: draft.text)
        }
        .frame(maxWidth: .infinity)
        .reviewPanel()
    }

    private func readyEditor() -> NSTextView? {
        guard !prompts.blocksCommands, !saving.blocksCommands, isCurrent(), let view = draft.editor.view else {
            return nil
        }
        if draft.editor.isComposing {
            waiting = true
            draft.editor.focus()
            return nil
        }
        waiting = false
        return view
    }

    private func ready(allowEmpty: Bool = false) -> Bool {
        guard let view = readyEditor() else { return false }
        return draft.canExport(liveText: WorkbenchText.snapshot(view.string), composing: draft.editor.isComposing,
                               current: isCurrent(), allowEmpty: allowEmpty)
    }

    private func saveFinal() {
        // The save request compares the live text before showing the panel
        // and again before publication. Avoid a second snapshot on entry.
        guard let field = readyEditor() else { return }
        let version = draft.version
        saving.begin(.final(version), text: draft.text, in: field, choose: chooseSaveLocation) { [weak field] in
            isCurrent() && draft.version == version && draft.editor.view === field && !draft.editor.isComposing
        }
    }

    private var footer: some View {
        HStack {
            Button {
                guard ready(allowEmpty: true) else { return }
                back(false)
            } label: {
                Label(tr("返回审阅"), systemImage: "chevron.left")
            }
            .keyboardShortcut(.cancelAction)
            .help(tr("返回审阅并保留手动修改 (Esc)"))
            if draft.hasChanges {
                Button(tr("放弃修改…")) {
                    guard ready(allowEmpty: true), draft.hasChanges else { return }
                    prompts.confirmDiscard = true
                }
                .help(tr("放弃成稿中的手动修改，保留审阅选择"))
            }
            Spacer()
            ReviewOutputActions(
                title: replacesInput ? tr("替换工作台原文") : tr("用作原文"),
                hint: replacesInput ? tr("用成稿替换工作台原文 (⌥⌘↩)。替换后可按 ⌥⌘Z 撤销。") : tr("用作原文 (⌥⌘↩)"),
                canUse: !draft.text.isEmpty && !WorkbenchText.equal(draft.text, destination),
                canCopy: !draft.text.isEmpty, copied: feedback.confirmed == draft.version,
                copyTitle: tr("复制成稿"), copyHint: tr("复制完整成稿 (⇧⌘C)"),
                saving: saving, source: .final(draft.version), save: saveFinal,
                use: {
                    guard ready(), !WorkbenchText.equal(draft.text, destination) else { return }
                    use(draft.text)
                },
                copy: {
                    guard ready() else { return }
                    let success = copyText(draft.text)
                    feedback.record(draft.version, succeeded: success)
                    prompts.copyFailed = !success
                }
            )
        }
    }
}
