import OneclickReview
import SwiftUI

// SwiftUI can deliver another command after requesting an alert and
// before AppKit presents it. Leave the alert's own buttons in control.
struct ReviewPrompts {
    var copyFailed = false
    var confirmDiscard = false
    var blocksCommands: Bool { copyFailed || confirmDiscard }
}

struct DraftReviewSheet: View {
    let input: String
    let result: String
    let monospaced: Bool
    // Compare owns two independent drafts. Its original can differ from
    // the working text that “Use as input” would replace.
    var workbenchInput: String? = nil
    var isCurrent: () -> Bool = { true }
    var copyText: (String) -> Bool = { PasteboardManager.shared.copy($0) }
    var chooseSaveLocation: ReviewSave.Choose = ReviewSave.choose
    let useAsInput: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @ViewState private var session: DraftReviewSession?
    @ViewState private var copyFeedback = ResultCopyFeedback<Set<Int>>()
    @StateObject private var saving = ReviewSave()
    @ViewState private var prompts = ReviewPrompts()
    @ViewState private var showingDetails = false
    @ViewState private var editing = ReviewEditingSession()
    @ViewState private var readingSelection = ReviewTextPane.ReadingSelection()

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            if let visit = editing.visit {
                ReviewFinalEditor(draft: visit.draft, monospaced: monospaced,
                                  destination: workbenchInput ?? input,
                                  replacesInput: workbenchInput?.isEmpty == false,
                                  isCurrent: { isEditing(visit) },
                                  back: { discard in
                    if isEditing(visit) { editing.leave(visit, discarding: discard) }
                }, copyText: copyText, chooseSaveLocation: chooseSaveLocation, use: { text in
                    guard isEditing(visit), canUseAsInput(text) else { return }
                    close()
                    useAsInput(text)
                })
                // A saved button can reopen editing before SwiftUI draws
                // the intervening review. Retire the previous editor anyway.
                .id(visit.id)
            } else if let session {
                header(session)
                HStack(alignment: .top, spacing: 14) {
                    choices(session)
                    reviewedOutput(session)
                }
                if let saved = editing.saved {
                    let hint = saved.matches(session)
                        ? tr("已保留你的成稿。此处只复制或保存勾选的预览，不含手动修改。")
                        : tr("勾选已更改。先前的成稿仍保留，此处只复制或保存当前预览。")
                    Label(hint, systemImage: "pencil.and.list.clipboard")
                        .font(.callout).foregroundStyle(Color.reviewContext)
                        .fixedSize(horizontal: false, vertical: true)
                }
                footer(session)
            } else {
                ProgressView(tr("正在本机对比文本…"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(20)
        .frame(width: 752, height: 448)
        .task {
            let comparison = try? await DraftReview.compare(input, result)
            guard !Task.isCancelled, isCurrent() else { return }
            if let comparison { session = DraftReviewSession(comparison) } else { dismiss() }
        }
        .interactiveDismissDisabled(editing.visit != nil || editing.saved != nil || saving.blocksCommands)
        .resultCopyFeedback($copyFeedback, revision: session?.excluded)
        .alert(confirmationTitle, isPresented: $editing.isConfirming, presenting: editing.confirmation) { question in
            Button(resumeTitle) { resolve(question, resume: true) }
            Button(discardTitle, role: .destructive) { resolve(question, resume: false) }
            Button(tr("取消"), role: .cancel) { editing.cancel(question) }
        } message: { question in
            switch question.intent {
            case .close:
                Text(tr("关闭审阅会清除成稿，不影响已保存的文件。要留下修改，请先回到成稿保存副本、复制或用作原文。"))
            case .usePreview:
                Text(tr("工作台将使用当前勾选的预览。手动修改不会写入原文，关闭审阅后无法找回。"))
            case .startOver:
                Text(tr("可以恢复先前的勾选并继续编辑，也可以放弃手动修改，从当前预览重新开始。"))
            }
        }
        .alert(tr("无法复制到剪贴板，请重试。"), isPresented: $prompts.copyFailed) {
            Button(tr("好"), role: .cancel) {}
        }
    }

    // SwiftUI can still deliver commands to the previous controls until
    // the next layout pass. Read the live state before acting on a choice.
    private var reviewing: Bool {
        !prompts.blocksCommands && !saving.blocksCommands && editing.canReview && session != nil && isCurrent()
    }

    private func isEditing(_ visit: ReviewEditingSession.Visit) -> Bool {
        editing.visit?.id == visit.id && session != nil && isCurrent()
    }

    private func openEditor(_ current: DraftReviewSession) {
        editing.open(current)
        guard editing.visit != nil else { return }
        copyFeedback.invalidateUnlessCurrent(nil)
        saving.feedback.invalidateUnlessCurrent(nil)
        showingDetails = false
        readingSelection.remember(current.preview)
    }

    private var confirmationTitle: String {
        switch editing.confirmation?.intent {
        case .close: tr("关闭审阅并放弃手动修改？")
        case .usePreview: tr("使用预览并放弃手动修改？")
        case .startOver: tr("勾选已更改，要继续上次的微调吗？")
        case nil: ""
        }
    }

    private var resumeTitle: String {
        if let session, editing.saved?.matches(session) == true { return tr("继续微调") }
        return tr("恢复原勾选并继续微调")
    }

    private var discardTitle: String {
        switch editing.confirmation?.intent {
        case .close: tr("放弃并关闭")
        case .usePreview: tr("放弃修改并使用预览")
        case .startOver: tr("放弃修改并重新微调")
        case nil: ""
        }
    }

    private func resolve(_ question: ReviewEditingSession.Confirmation, resume: Bool) {
        guard !prompts.blocksCommands, isCurrent(), var current = session,
              resume || question.intent != .usePreview || canUseAsInput(current.preview.text) else {
            editing.cancel(question)
            return
        }
        guard editing.resolve(question, in: &current, restoringChoices: resume) else { return }
        if resume || question.intent == .startOver {
            session = current
            openEditor(current)
        } else if question.intent == .close {
            close()
        } else {
            close()
            useAsInput(current.preview.text)
        }
    }

    private func updateReview(_ change: (inout DraftReviewSession) -> Void) {
        guard reviewing, var current = session else { return }
        change(&current)
        session = current
    }

    private func header(_ state: DraftReviewSession) -> some View {
        let total = state.review.edits.count
        let selected = total - state.excluded.count
        let summary = tr("已采用 \(selected) / \(total)")
        return HStack(spacing: 10) {
            Label(tr("审阅改动"), systemImage: "checklist").font(.title2.weight(.semibold)).fixedSize()
                .accessibilityHeading(.h1)
            ViewThatFits(in: .horizontal) {
                Text(summary).fixedSize()
                Text(verbatim: "\(selected) / \(total)").accessibilityLabel(summary)
            }
            .foregroundStyle(Color.reviewContext).monospacedDigit()
            Spacer(minLength: 0)
            if !state.marked.isEmpty {
                Menu {
                    Button(tr("定位到下一处数字或链接")) { updateReview { $0.nextMarked() } }
                    Button(Self.keepMarkedTitle(state)) { updateReview { $0.keepMarked() } }
                        .disabled(!state.canKeepMarked)
                    Divider()
                    Text(tr("仅提示可能有改动的数字和链接，请自行核对。"))
                    Text(tr("标记处会整组恢复原文，按 ⌘Z 可一次撤销。"))
                } label: {
                    Label(tr("\(state.marked.count) 处标记"), systemImage: "flag")
                }
                .fixedSize()
                .help(tr("仅提示可能有改动的数字和链接，请自行核对。"))
            }
            HStack(spacing: 4) {
                Button { updateReview { $0.undo() } } label: { Label(tr("撤销"), systemImage: "arrow.uturn.backward") }
                    .help(tr("撤销上一次选择 (⌘Z)"))
                    .disabled(!state.canUndo)
                Button { updateReview { $0.redo() } } label: { Label(tr("重做"), systemImage: "arrow.uturn.forward") }
                    .help(tr("重做选择 (⇧⌘Z)"))
                    .disabled(!state.canRedo)
            }
            .labelStyle(.iconOnly)
            .background(ReviewCommandKeys { action in
                guard reviewing, !showingDetails, var current = session else { return false }
                switch action {
                case .undo where current.canUndo: current.undo()
                case .redo where current.canRedo: current.redo()
                case .nextTask where !current.taskWarnings.isEmpty: current.nextTaskWarning()
                case .taskDestination:
                    guard let id = current.focus, current.taskWarnings[id] != nil else { return false }
                    current.locateTaskDestination(id)
                case .taskBack where current.canReturnFromTask: current.returnFromTask()
                default: return false
                }
                session = current
                return true
            })
            Button(tr("采用全部")) { updateReview { $0.chooseAll(true) } }
                .help(tr("勾选所有改动，按 ⌘Z 可一次撤销。"))
                .disabled(state.excluded.isEmpty)
            Button(tr("保留全部原文")) { updateReview { $0.chooseAll(false) } }
                .help(tr("取消勾选所有改动，保留全部原文。按 ⌘Z 可一次撤销。"))
                .disabled(state.excluded.count == total)
        }
    }

    // The flag menu navigates every marked edit, even after some are kept.
    // Its batch action only changes the ones that are still checked.
    static func keepMarkedTitle(_ state: DraftReviewSession) -> String {
        let remaining = state.marked.count { !state.excluded.contains($0) }
        if remaining == 0 { return tr("所有标记处已保留原文") }
        if remaining == state.marked.count { return tr("标记处保留原文") }
        return tr("标记处保留原文（剩余 \(remaining) 处）")
    }

    private func choices(_ state: DraftReviewSession) -> some View {
        let review = state.review
        return VStack(alignment: .leading, spacing: 0) {
            if state.taskWarnings.isEmpty {
                Text(review.grouped ? tr("改动已分组，取消勾选可保留原文") : tr("取消勾选可保留该处原文"))
                    .font(.callout).foregroundStyle(Color.reviewContext)
                    .padding(.horizontal, 14).frame(height: 36)
            } else {
                ReviewTaskNotice(missing: state.missingTasks, repeated: state.taskWarnings.count - state.missingTasks,
                                 canReturn: state.canReturnFromTask,
                                 back: { navigateTask(state) { $0.returnFromTask() } },
                                 next: { navigateTask(state) { $0.nextTaskWarning() } })
            }
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(review.edits) { edit in
                            choice(edit, state: state)
                                .id(edit.id)
                        }
                    }
                }
                .task {
                    // Returning from the editable copy recreates the list,
                    // but does not change the current navigation request.
                    guard let focus = state.focus, focus > 0 else { return }
                    await Task.yield()
                    guard !Task.isCancelled, reviewing, session?.focus == focus else { return }
                    proxy.scrollTo(focus, anchor: .center)
                }
                .onChange(of: state.reveal) { _ in
                    if reviewing, let focus = session?.focus { proxy.scrollTo(focus) }
                }
            }
        }
        .frame(width: 340)
        .reviewPanel()
    }

    private func navigateTask(_ state: DraftReviewSession, _ action: (inout DraftReviewSession) -> Void) {
        guard !showingDetails, session?.preview === state.preview else { return }
        updateReview(action)
    }

    func choice(_ edit: DraftReview.Edit, state: DraftReviewSession) -> some View {
        let focused = state.focus == edit.id
        let keptOriginal = state.excluded.contains(edit.id)
        let offset = state.focusOffsets[edit.id]
        let warning = state.taskWarnings[edit.id]
        return HStack(alignment: .top, spacing: 6) {
            Toggle(Self.choiceLabel(edit, offset: offset), isOn: Binding(
                get: { !keptOriginal },
                set: { use in updateReview { $0.choose(use, at: edit.id) } }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()
            VStack(alignment: .leading, spacing: 4) {
                Button { updateReview { $0.select(edit.id) } } label: {
                    if let context = state.review.context(for: edit.id) {
                        change(edit, context: context, offset: offset, keptOriginal: keptOriginal)
                    }
                }
                .buttonStyle(.plain)
                // The current location and the decision are independent.
                .accessibilityValue(keptOriginal ? tr("已保留原文") : tr("已采用改动"))
                .accessibilityAddTraits(focused ? .isSelected : [])
                .accessibilityHint(tr("在右侧文本中定位，不改变勾选状态。"))
                if let warning {
                    let line = String(warning.proposedLine)
                    let label = warning.issue == .missing
                        ? tr("原任务缺失，查看修订稿第 \(line) 行")
                        : tr("原任务重复，查看修订稿第 \(line) 行")
                    Button { navigateTask(state) { $0.locateTaskDestination(edit.id) } } label: {
                        Label(label, systemImage: "arrow.turn.down.right")
                    }
                    .buttonStyle(.link).font(.callout)
                    .help(tr("定位到该任务在修订稿中的位置，保留勾选。选中此行后按 ⌥⌘L。"))
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(focused ? Color.accentColor.opacity(0.10) : Color.clear)
        .overlay(alignment: .leading) {
            if focused { Rectangle().fill(Color.accentColor).frame(width: 3) }
        }
        .overlay(alignment: .bottom) {
            if edit.id != state.review.edits.count - 1 { Divider().padding(.leading, 38) }
        }
    }

    private static let fragmentLimit = 48

    /// The full count matters when two different runs would both truncate to
    /// the same row of dots. Keep this description out of the selectable text.
    static func whitespaceRun(_ value: Substring) -> String? {
        guard let (first, count) = DraftReviewSession.uniformSpacing(value) else { return nil }
        switch first {
        case " ": return tr("空格数 \(count)")
        case "\t": return tr("制表符数 \(count)")
        case "\u{a0}": return tr("不换行空格数 \(count)")
        case "\r\n", "\n", "\r":
            let kind = first == "\r\n" ? "CRLF" : (first == "\n" ? "LF" : "CR")
            return tr("\(kind) 换行数 \(count)")
        default: return "\(whitespaceMark(first)) × \(count)"
        }
    }

    private static func spokenMark(_ value: Substring) -> String? {
        value.isEmpty ? tr("此处没有文本") : whitespaceRun(value)
    }

    /// A checkbox reached on its own should identify the edit without
    /// requiring a second stop on the adjacent navigation button.
    static func choiceLabel(_ edit: DraftReview.Edit, offset: Int? = nil) -> String {
        let offset = offset ?? DraftReviewSession.focusOffset(edit)
        func phrase(_ value: Substring) -> String {
            spokenMark(value) ?? visible(value, offset: offset)
        }
        let before = phrase(edit.original), after = phrase(edit.proposed)
        return tr("采用第 \(edit.id + 1) 处改动，修改前 \(before)，修改后 \(after)")
    }

    private func change(_ edit: DraftReview.Edit, context: (left: Substring, right: Substring),
                        offset: Int, keptOriginal: Bool) -> some View {
        let left = context.left.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).last ?? ""
        let right = context.right.prefix(while: { !$0.isNewline })
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(tr("第 \(String(edit.line)) 行")).foregroundStyle(Color.reviewContext)
                    .accessibilityLabel(tr("定位第 \(edit.id + 1) 处改动，第 \(String(edit.line)) 行"))
                if edit.details.contains(.number) { Label(tr("数字"), systemImage: "number") }
                if edit.details.contains(.link) { Label(tr("链接"), systemImage: "link") }
                if keptOriginal {
                    Spacer(minLength: 0)
                    Text(tr("已保留原文")).fontWeight(.medium)
                        .accessibilityHidden(true)
                }
            }
            .font(.caption.monospacedDigit()).lineLimit(1)
            fragment(edit.original, offset: offset, left: left, right: right, proposed: false, keptOriginal: keptOriginal)
            fragment(edit.proposed, offset: offset, left: left, right: right, proposed: true, keptOriginal: keptOriginal)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func fragment(_ value: Substring, offset: Int, left: Substring, right: Substring,
                          proposed: Bool, keptOriginal: Bool) -> some View {
        let used = proposed != keptOriginal
        let color: Color = keptOriginal ? (used ? .primary : .reviewContext) : (proposed ? .green : .red)
        let icon = keptOriginal ? (used ? "checkmark" : "xmark") : (proposed ? "plus" : "minus")
        let visible = Self.visible(value, offset: offset)
        let padding = max(0, (32 - visible.count) / 2)
        let prefix = offset > 0 ? "" : Self.snippet(left, length: padding, leading: true)
        let suffix = Self.snippet(right, length: padding, leading: false)
        let spoken = Self.spokenMark(value).map { mark in
            [prefix, mark, suffix].filter { !$0.isEmpty }.joined(separator: " ")
        } ?? (prefix + visible + suffix)
        return HStack(spacing: 6) {
            Image(systemName: icon).font(.caption.weight(.bold)).foregroundStyle(color)
                .frame(width: 11)
                .accessibilityLabel(proposed ? tr("修改后") : tr("修改前"))
                // The checkmark marks kept text. Only the focused row is selected.
                .accessibilityRemoveTraits(.isSelected)
            Group {
                Text(verbatim: prefix).foregroundColor(.reviewContext)
                + Text(verbatim: visible).fontWeight(.semibold)
                    .underline(used && !value.isEmpty, color: color)
                    .strikethrough(!used && !value.isEmpty, color: color)
                + Text(verbatim: suffix).foregroundColor(.reviewContext)
            }
            .lineLimit(1)
            .accessibilityLabel(Text(verbatim: spoken))
        }
    }

    /// Trim at word boundaries where possible. Ellipses belong only to the list.
    static func snippet(_ context: Substring, length: Int, leading: Bool) -> String {
        guard length > 0 else { return "" }
        guard context.count > length else { return String(context) }
        var part = leading ? context.suffix(length) : context.prefix(length)
        let edge = leading ? part.first : part.last
        if let edge, edge.isASCII && (edge.isLetter || edge.isNumber) {
            if leading, let start = part.firstIndex(where: \.isWhitespace) {
                part = part[start...]
            } else if !leading, let end = part.lastIndex(where: \.isWhitespace) {
                part = part[..<end]
            }
        }
        return leading ? "…" + part : part + "…"
    }

    private static func whitespaceMark(_ character: Character) -> String {
        switch character {
        case " ": return "·"
        case "\t": return "⇥"
        case "\r\n": return "␍↵"
        case "\r": return "⟨CR⟩"
        case "\n": return "↵"
        case "\u{a0}": return "⟨NBSP⟩"
        default: return character.unicodeScalars.map { String(format: "U+%04X", $0.value) }.joined(separator: " ")
        }
    }

    /// Whitespace markers are presentation only. Saving and copying use the
    /// exact accepted slices, including tabs and original line endings.
    static func visible(_ value: Substring, offset: Int = 0) -> String {
        if value.isEmpty { return "∅" }
        var text = ""
        var fragment = value
        if offset > 0 {
            if let run = whitespaceRun(value) { return run }
            let change = String.Index(utf16Offset: offset, in: value)
            let context = value.first?.isWhitespace == true ? 1 : 4
            fragment = value[value[..<change].suffix(context).startIndex...]
            text = "…"
        }
        let sample = fragment.prefix(fragmentLimit)
        let spaces = sample.allSatisfy(\.isWhitespace)
        if offset == 0, spaces, sample.count > 8, let summary = whitespaceRun(value) { return summary }
        for character in sample {
            if character.isWhitespace && (spaces || character != " ") { text += whitespaceMark(character) }
            else { text.append(character) }
        }
        if sample.endIndex != value.endIndex { text += "…" }
        return text
    }

    private func reviewedOutput(_ state: DraftReviewSession) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Label(tr("采用后的文本"), systemImage: "doc.plaintext").font(.headline)
                Spacer()
                if let focus = state.focus {
                    let total = state.review.edits.count
                    Text(verbatim: "\(focus + 1) / \(total)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(Color.reviewContext)
                        .accessibilityLabel(tr("第 \(focus + 1) 处改动，共 \(total) 处"))
                    HStack(spacing: 4) {
                        Button { if reviewing { showingDetails.toggle() } } label: {
                            Label(tr("查看完整改动"), systemImage: "info.circle")
                        }
                        .keyboardShortcut("i", modifiers: .command)
                        .help(tr("查看完整改动 (⌘I)"))
                        .popover(isPresented: $showingDetails) {
                            ReviewDetailView(edit: state.review.edits[focus], monospaced: monospaced,
                                             offset: state.focusOffsets[focus])
                        }
                        Button { updateReview { $0.move(.previous) } } label: {
                            Label(tr("上一处改动"), systemImage: "chevron.up")
                        }
                        .keyboardShortcut(.upArrow, modifiers: [.command, .option])
                        .help(tr("上一处改动 (⌥⌘↑)"))
                        .disabled(!state.canGoBack)
                        Button { updateReview { $0.move(.next) } } label: {
                            Label(tr("下一处改动"), systemImage: "chevron.down")
                        }
                        .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                        .help(tr("下一处改动 (⌥⌘↓)"))
                        .disabled(!state.canGoForward)
                    }
                    .labelStyle(.iconOnly)
                }
            }
            .padding(.horizontal, 14).frame(height: 36)
            Divider()
            ReviewTextPane(preview: state.preview, excluded: state.excluded, focus: state.focus,
                           reveal: state.reveal, monospaced: monospaced,
                           focusOffset: state.focus.map { state.focusOffsets[$0] } ?? 0,
                           sessionID: state.id, readingSelection: readingSelection)
        }
        .frame(maxWidth: .infinity)
        .reviewPanel()
    }

    private func close() {
        // A late button or key event must not export text after dismissal.
        editing.finish()
        session = nil
        dismiss()
    }

    func canUseAsInput(_ text: String) -> Bool {
        !text.isEmpty && !WorkbenchText.equal(text, workbenchInput ?? input)
    }

    // In Compare, keeping every original passage can still replace
    // a different draft in the workbench. Name the destination.
    var inputActionTitle: String {
        workbenchInput?.isEmpty == false ? tr("替换工作台原文") : tr("用作原文")
    }

    func inputActionHelp(_ state: DraftReviewSession) -> String {
        guard workbenchInput?.isEmpty == false else { return tr("用作原文 (⌥⌘↩)") }
        if state.excluded.count == state.review.edits.count {
            return tr("用对比原稿替换工作台原文 (⌥⌘↩)。替换后可按 ⌥⌘Z 撤销。")
        }
        return tr("用预览内容替换工作台原文 (⌥⌘↩)。替换后可按 ⌥⌘Z 撤销。")
    }

    private func savePreview() {
        // A queued shortcut may still have the previous button's action.
        // Require the live choices and the text pane to agree before saving.
        guard reviewing, !showingDetails, let preview = session?.preview,
              let field = readingSelection.field(for: preview) else { return }
        saving.begin(.preview(ObjectIdentifier(preview)), text: preview.text, in: field,
                     choose: chooseSaveLocation) { [weak field] in
            isCurrent() && editing.canReview && !showingDetails && session?.preview === preview &&
                readingSelection.field(for: preview) === field
        }
    }

    private func footer(_ state: DraftReviewSession) -> some View {
        let text = state.preview.text
        let copied = copyFeedback.confirmed == state.excluded
        return HStack {
            Button(tr("关闭")) {
                guard reviewing, let session else { return }
                if editing.saved != nil { editing.request(.close, in: session) }
                else { close() }
            }
            .keyboardShortcut(.cancelAction)
            .help(tr("关闭 (Esc)"))
            if let focus = state.focus {
                let use = state.excluded.contains(focus)
                let label = use ? tr("采用此处改动") : tr("此处保留原文")
                Button { updateReview { $0.toggleFocused() } } label: {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            Text(label)
                            Text(verbatim: "⌘K").foregroundStyle(Color.reviewContext)
                        }.fixedSize()
                        Text(label).fixedSize()
                    }
                }
                .accessibilityLabel(use ? tr("采用第 \(focus + 1) 处改动") : tr("第 \(focus + 1) 处保留原文"))
                .accessibilityValue(use ? tr("已保留原文") : tr("已采用改动"))
                .keyboardShortcut("k", modifiers: .command)
                .help(tr("切换当前改动的选择 (⌘K)"))
                .layoutPriority(1)
            }
            let sameChoices = editing.saved?.matches(state) == true
            Button {
                guard reviewing, let session else { return }
                openEditor(session)
            } label: {
                Label(sameChoices ? tr("继续微调") : tr("微调成稿"), systemImage: "pencil").fixedSize()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .help(sameChoices ? tr("继续编辑保留的成稿 (⇧⌘E)") : tr("编辑成稿副本，保留审阅选择 (⇧⌘E)"))
            Spacer(minLength: 14)
            ReviewOutputActions(title: inputActionTitle, hint: inputActionHelp(state),
                                canUse: canUseAsInput(text), canCopy: !text.isEmpty, copied: copied,
                                copyTitle: editing.saved == nil ? tr("复制结果") : tr("复制预览"),
                                copyHint: editing.saved == nil ? tr("复制结果 (⇧⌘C)") : tr("只复制当前勾选的预览 (⇧⌘C)"),
                                saving: saving, source: .preview(ObjectIdentifier(state.preview)),
                                save: savePreview,
                                use: {
                guard reviewing, let session, canUseAsInput(session.preview.text) else { return }
                if editing.saved != nil {
                    editing.request(.usePreview, in: session)
                    return
                }
                close()
                useAsInput(session.preview.text)
            }, copy: {
                guard reviewing, let session, !session.preview.text.isEmpty else { return }
                let success = copyText(session.preview.text)
                copyFeedback.record(session.excluded, succeeded: success)
                prompts.copyFailed = !success
            })
        }
    }
}

/// Only show confirmed omissions or repetitions in the checked preview.
/// The editable copy has an independent buffer and no task analysis.
struct ReviewTaskNotice: View {
    let missing: Int
    let repeated: Int
    let canReturn: Bool
    let back: () -> Void
    let next: () -> Void

    var body: some View {
        let summary = tr("预览中缺失 \(missing) 项 · 重复 \(repeated) 项")
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange).accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                Text(summary).fixedSize()
                Text(tr("缺失 \(missing) 项 · 重复 \(repeated) 项"))
            }
            .font(.callout.monospacedDigit())
            .accessibilityLabel(summary)
            .help(tr("清单调序后，部分勾选会让预览中的任务缺失或重复。可逐项定位，勾选由你决定。"))
            Spacer(minLength: 0)
            Button(action: back) { Label(tr("返回上次定位"), systemImage: "chevron.backward") }
                .labelStyle(.iconOnly)
                .help(tr("返回上次定位 (⌥⌘B)"))
                .disabled(!canReturn)
            Button(tr("下一项"), action: next)
                .accessibilityLabel(tr("定位下一项缺失或重复的任务"))
                .help(tr("定位下一项缺失或重复的任务 (⌥⌘J)"))
        }
        .controlSize(.small)
        .padding(.horizontal, 12).frame(height: 36)
    }
}

struct ReviewOutputActions: View {
    let title: String
    let hint: String
    let canUse: Bool
    let canCopy: Bool
    let copied: Bool
    let copyTitle: String
    let copyHint: String
    @ObservedObject var saving: ReviewSave
    let source: ReviewSave.Source
    let save: () -> Void
    let use: () -> Void
    let copy: () -> Void

    var body: some View {
        Button(action: use) {
            // Keep the replacement destination legible with longer translations.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    Text(title)
                    Text(verbatim: "⌥⌘↩").foregroundStyle(Color.reviewContext)
                }.fixedSize()
                Text(title).fixedSize()
            }
        }
        .accessibilityLabel(title)
        .keyboardShortcut(.return, modifiers: [.option, .command])
        .help(hint)
        .disabled(!canUse || saving.blocksCommands)
        ReviewSaveButton(saving: saving, source: source, action: save)
            .disabled(!canCopy)
        Button(action: copy) {
            ResultCopyLabel(copied: copied, title: copyTitle).fixedSize()
        }
        .buttonStyle(.borderedProminent)
        .keyboardShortcut("c", modifiers: [.command, .shift])
        .help(copyHint)
        .disabled(!canCopy || saving.blocksCommands)
    }
}

/// Show the complete selected slices, including any words in a grouped
/// change. Use selectable plain text with link detection turned off.
struct ReviewDetailView: View {
    let edit: DraftReview.Edit
    let monospaced: Bool
    var offset = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            part(tr("修改前"), edit.original)
            part(tr("修改后"), edit.proposed)
        }
        .padding(16)
        .frame(width: 448, height: 306)
    }

    private func part(_ title: String, _ value: Substring) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.headline).accessibilityHeading(.h2)
                let run = DraftReviewSheet.whitespaceRun(value)
                if run != nil || offset > 0 || (!value.isEmpty && value.allSatisfy(\.isWhitespace)) {
                    Text(verbatim: run ?? DraftReviewSheet.visible(value, offset: offset))
                        .font(.callout.monospacedDigit()).foregroundStyle(Color.reviewContext).lineLimit(1)
                }
            }
            if value.isEmpty {
                Text(tr("此处没有文本")).foregroundStyle(Color.reviewContext)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .reviewPanel()
            } else {
                NativeTextPane(text: String(value), monospaced: monospaced, label: title,
                               pointSize: 14, inset: NSSize(width: 8, height: 10))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .reviewPanel()
            }
        }
    }
}

extension Color {
    // Surrounding words can change the meaning of an edit. Keep them
    // legible even on the tinted background of the focused row.
    static let reviewContext = Color.primary.opacity(0.72)
}

extension View {
    func reviewPanel() -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return background(Color(nsColor: .textBackgroundColor), in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.secondary.opacity(0.20)))
    }
}

// Keep shortcuts in the review window. A lazy row can leave the screen
// or still represent the previous task when the next key arrives. Read
// the live focus, and distinguish Undo from Redo when both are enabled.
private struct ReviewCommandKeys: NSViewRepresentable {
    enum Action { case undo, redo, nextTask, taskDestination, taskBack }
    let perform: (Action) -> Bool

    final class KeyView: NSView {
        var perform: ((Action) -> Bool)?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard event.type == .keyDown, let window, event.window === window,
                  !isHiddenOrHasHiddenAncestor, window.attachedSheet == nil,
                  !window.isVisible || window.isKeyWindow,
                  let key = event.charactersIgnoringModifiers?.lowercased() else { return false }
            if let editor = window.firstResponder as? NSTextView, editor.isEditable || editor.hasMarkedText() {
                return false
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
            switch (key, flags) {
            case ("z", .command): return perform?(.undo) == true
            case ("z", [.command, .shift]): return perform?(.redo) == true
            case ("j", [.command, .option]): return perform?(.nextTask) == true
            case ("l", [.command, .option]): return perform?(.taskDestination) == true
            case ("b", [.command, .option]): return perform?(.taskBack) == true
            default: return false
            }
        }
    }

    func makeNSView(context: Context) -> KeyView { KeyView(frame: .zero) }

    func updateNSView(_ view: KeyView, context: Context) {
        view.perform = context.environment.isEnabled ? perform : nil
    }

    static func dismantleNSView(_ view: KeyView, coordinator: ()) { view.perform = nil }
}
