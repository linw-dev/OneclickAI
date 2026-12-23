import SwiftUI

struct DraftReviewSheet: View {
    let input: String
    let result: String
    let monospaced: Bool
    let useAsInput: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @ViewState private var review: DraftReview?
    @ViewState private var excluded = Set<Int>()
    @ViewState private var lastChanged: Int?
    @ViewState private var copied = false
    @ViewState private var copyFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            if let review {
                let preview = review.preview(rejecting: excluded)
                header(review)
                HStack(alignment: .top, spacing: 14) {
                    choices(review)
                    reviewedOutput(preview)
                }
                footer(preview.text)
            } else {
                ProgressView(tr("正在本机对比文本…"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(20)
        .frame(width: 752, height: 448)
        .task {
            let comparison = try? await DraftReview.compare(input, result)
            guard !Task.isCancelled else { return }
            if let comparison { review = comparison } else { dismiss() }
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = false }
        }
        .alert(tr("无法复制到剪贴板，请重试。"), isPresented: $copyFailed) {
            Button(tr("好"), role: .cancel) {}
        }
    }

    private func header(_ review: DraftReview) -> some View {
        HStack(spacing: 10) {
            Label(tr("审阅改动"), systemImage: "checklist").font(.title2.weight(.semibold))
            Text(tr("已采用 \(review.edits.count - excluded.count) / \(review.edits.count)"))
                .foregroundStyle(.secondary).monospacedDigit()
            Spacer()
            Button(tr("采用全部")) { choose([], at: nil) }.disabled(excluded.isEmpty)
            Button(tr("保留原文")) { choose(Set(review.edits.indices), at: nil) }
                .disabled(excluded.count == review.edits.count)
        }
    }

    private func choices(_ review: DraftReview) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(review.grouped ? tr("改动已分组，取消勾选可保留原文") : tr("取消勾选可保留该处原文"))
                .font(.callout).foregroundStyle(.secondary)
                .padding(.horizontal, 14).frame(height: 36)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(review.edits) { edit in
                        let context = review.context(for: edit)
                        Toggle(isOn: Binding(
                            get: { !excluded.contains(edit.id) },
                            set: { use in
                                var updated = excluded
                                if use { updated.remove(edit.id) } else { updated.insert(edit.id) }
                                choose(updated, at: edit.id)
                            }
                        )) {
                            change(edit, context: context)
                        }
                        .toggleStyle(.checkbox)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 11)
                        .background(lastChanged == edit.id ? Color.accentColor.opacity(0.07) : Color.clear)
                        if edit.id != review.edits.count - 1 { Divider().padding(.leading, 38) }
                    }
                }
            }
        }
        .frame(width: 340)
        .reviewPanel()
    }

    private func change(_ edit: DraftReview.Edit, context: (left: Substring, right: Substring)) -> some View {
        let left = context.left.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).last ?? ""
        let right = context.right.prefix(while: { !$0.isNewline })
        return VStack(alignment: .leading, spacing: 4) {
            Text(tr("第 \(edit.line) 行")).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            fragment(edit.original, left: left, right: right, added: false)
            fragment(edit.proposed, left: left, right: right, added: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func fragment(_ value: Substring, left: Substring, right: Substring, added: Bool) -> some View {
        let color: Color = added ? .green : .red
        let visible = Self.visible(value)
        let padding = max(0, (32 - visible.count) / 2)
        let prefix = Self.snippet(left, length: padding, leading: true)
        let suffix = Self.snippet(right, length: padding, leading: false)
        return HStack(spacing: 6) {
            Image(systemName: added ? "plus" : "minus").font(.caption.weight(.bold)).foregroundStyle(color)
                .frame(width: 11)
                .accessibilityLabel(added ? tr("修改后") : tr("修改前"))
            Group {
                Text(verbatim: prefix).foregroundColor(.secondary)
                + Text(verbatim: visible).fontWeight(.semibold)
                    .underline(added && !value.isEmpty, color: color)
                    .strikethrough(!added && !value.isEmpty, color: color)
                + Text(verbatim: suffix).foregroundColor(.secondary)
            }
            .lineLimit(1)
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

    /// Whitespace markers are presentation only. The clipboard always receives
    /// the exact accepted slices, including tabs and original line endings.
    static func visible(_ value: Substring) -> String {
        if value.isEmpty { return "∅" }
        let sample = value.prefix(48)
        let spaces = sample.allSatisfy(\.isWhitespace)
        var text = ""
        for character in sample {
            if character == "\t" { text += "⇥" }
            else if character.isNewline { text += character == "\r\n" ? "␍↵" : "↵" }
            else if spaces && character.isWhitespace { text += "·" }
            else { text.append(character) }
        }
        if sample.endIndex != value.endIndex { text += "…" }
        return text
    }

    private func reviewedOutput(_ preview: DraftReview.Preview) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(tr("采用后的文本"), systemImage: "doc.plaintext")
                .font(.headline).padding(.horizontal, 14).frame(height: 36)
            Divider()
            ReviewTextPane(preview: preview, excluded: excluded, focus: lastChanged, monospaced: monospaced)
        }
        .frame(maxWidth: .infinity)
        .reviewPanel()
    }

    private func choose(_ changes: Set<Int>, at index: Int?) {
        excluded = changes
        lastChanged = index
        copied = false
    }

    private func footer(_ text: String) -> some View {
        HStack {
            Button(tr("关闭")) { dismiss() }.keyboardShortcut(.cancelAction)
            Spacer()
            Button(tr("用作原文")) {
                dismiss()
                useAsInput(text)
            }
            .disabled(WorkbenchText.equal(text, input) || text.isEmpty)
            Button {
                copied = PasteboardManager.shared.copy(text)
                copyFailed = !copied
            } label: {
                Label(copied ? tr("已复制") : tr("复制结果"), systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(text.isEmpty)
        }
    }
}

private extension View {
    func reviewPanel() -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return background(Color(nsColor: .textBackgroundColor), in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.secondary.opacity(0.20)))
    }
}

/// Temporary TextKit attributes never become part of copied or edited text.
private struct ReviewTextPane: NSViewRepresentable {
    let preview: DraftReview.Preview
    let excluded: Set<Int>
    let focus: Int?
    let monospaced: Bool

    func makeNSView(context: Context) -> NSScrollView { NativeTextPane.makeScrollView() }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView,
              let manager = view.layoutManager, let storage = view.textStorage else { return }
        if WorkbenchText.equal(view.string, preview.text), !view.isEditable { return }
        manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: NSRange(location: 0, length: storage.length))
        NativeTextPane(text: preview.text, monospaced: monospaced, label: tr("采用后的文本"), pointSize: 14)
            .apply(to: scroll)
        for (index, range) in preview.ranges.enumerated() where !excluded.contains(index) && range.length > 0 {
            manager.addTemporaryAttribute(.backgroundColor, value: NSColor.systemGreen.withAlphaComponent(0.18),
                                          forCharacterRange: range)
        }
        if let focus, preview.ranges.indices.contains(focus) {
            view.scrollRangeToVisible(preview.ranges[focus])
        }
    }
}
