import OneclickReview
import SwiftUI
import UniformTypeIdentifiers

struct DraftComparisonView: View {
    @ObservedObject var model: DraftComparison
    let ready: () -> Bool
    var workbenchInput: String? = nil
    let accept: (String, Int) -> Void
    @ViewState private var review: ReviewProgress.Request?
    @ViewState private var confirmExample = false
    @ViewState private var noText = false

    var body: some View {
        let status = model.pair.status
        VStack(alignment: .leading, spacing: 18) {
            toolbar
            HStack(alignment: .top, spacing: 14) {
                ComparisonEditor(model: model, side: .original, noText: $noText, ready: ready)
                ComparisonEditor(model: model, side: .revision, noText: $noText, ready: ready)
            }
            HStack(spacing: 12) {
                hint(for: status)
                    .font(.callout)
                    .foregroundStyle(status == .oversized ? Color.orange : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                ReviewButton(progress: model.reviewProgress, comparing: true) {
                    guard review == nil, ready() else { return }
                    review = model.reviewDrafts()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(status != .ready || model.readingFile != nil)
            }
        }
        .sheet(item: $review) { request in
            DraftReviewSheet(request: request, workbenchInput: workbenchInput,
                             isPresented: { review?.id == request.id }) {
                accept($0, request.version)
            }
        }
        .onChange(of: model.version) { _ in
            if review?.isCurrent == false { review = nil }
        }
        .alert(tr("用示例替换两份草稿？"), isPresented: $confirmExample) {
            Button(tr("使用示例"), role: .destructive) { model.loadSample() }
            Button(tr("取消"), role: .cancel) {}
        }
        .alert(tr("剪贴板中没有可粘贴的文本"), isPresented: $noText) {
            Button(tr("好"), role: .cancel) {}
        }
    }

    private var toolbar: some View {
        HStack(spacing: 16) {
            Button { if ready() { model.swap() } } label: {
                Label(tr("交换两侧"), systemImage: "arrow.left.arrow.right")
            }
            .disabled(WorkbenchText.equal(model.pair.original, model.pair.revision))
            Button { if ready() { model.clear() } } label: {
                Label(tr("清空两侧"), systemImage: "xmark.circle")
            }
            .disabled(model.pair.original.isEmpty && model.pair.revision.isEmpty)
            if model.canUndo {
                Button {
                    let window = model.originalEditor.view?.window ?? model.revisionEditor.view?.window
                    guard let root = window?.contentView, ready() else { return }
                    model.undo()
                    // The next queued edit can reach TextKit before SwiftUI renders either draft.
                    root.layoutSubtreeIfNeeded()
                } label: {
                    Label(tr("撤销"), systemImage: "arrow.uturn.backward")
                }
                .keyboardShortcut("z", modifiers: [.command, .option])
                .help(tr("恢复上一次操作前的两份草稿 (⌥⌘Z)"))
            }
            Spacer()
            Button {
                guard ready() else { return }
                if model.pair.original.isEmpty && model.pair.revision.isEmpty { model.loadSample() }
                else { confirmExample = true }
            } label: {
                Label(tr("载入示例"), systemImage: "doc.text")
            }
            .buttonStyle(.link)
            .disabled(model.pair.isSample)
        }
        .buttonStyle(.borderless)
        .frame(height: 32)
    }

    @ViewBuilder
    private func hint(for status: DraftComparison.Status) -> some View {
        switch status {
        case .missing:
            Label(tr("在两侧输入或粘贴文本，再逐处审阅改动。"), systemImage: "rectangle.split.2x1")
        case .oversized:
            Label(tr("每份草稿最多可审阅 128 KiB，请分段对比。"), systemImage: "exclamationmark.triangle")
        case .identical:
            Label(tr("两份草稿完全相同。"), systemImage: "checkmark.circle")
        case .ready:
            if !model.pair.isSample, let sample = model.pair.samples.first {
                Label(sample == .original ? tr("原稿仍是示例，请确认后再审阅。") : tr("修订稿仍是示例，请确认后再审阅。"),
                      systemImage: "info.circle")
            } else {
                ReviewHint(progress: model.reviewProgress, sample: model.pair.isSample)
            }
        }
    }

    private struct ReviewHint: View {
        @ObservedObject var progress: ReviewProgress
        let sample: Bool

        var body: some View {
            if progress.canResume {
                Label(tr("修改草稿、切换模式或关闭工作台会清除审阅进度。"), systemImage: "clock.arrow.circlepath")
            } else if sample {
                Label(tr("试试选用新措辞，保留 15:00 的会议时间。"), systemImage: "lightbulb")
            } else {
                Label(tr("逐处选择要保留的改动，两份草稿都会保留。"), systemImage: "checklist")
            }
        }
    }
}

private struct ComparisonEditor: View {
    @ObservedObject var model: DraftComparison
    let side: DraftComparison.Side
    @Binding var noText: Bool
    let ready: () -> Bool
    private var editor: NativeTextPane.Editor { side == .original ? model.originalEditor : model.revisionEditor }
    @FocusState private var focused: Bool

    var body: some View {
        let title = side == .original ? tr("原稿") : tr("修订稿")
        let text = model.pair[side]
        let sample = model.pair.samples.contains(side)
        let editorLabel = sample ? tr("\(title)（示例）") : title
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    if ready() { editor.focus() }
                } label: {
                    HStack(spacing: 6) {
                        Label(title, systemImage: side == .original ? "doc.plaintext" : "square.and.pencil")
                            .font(.headline)
                        Text(verbatim: side == .original ? "⌥⌘←" : "⌥⌘→")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .keyboardShortcut(side == .original ? .leftArrow : .rightArrow, modifiers: [.option, .command])
                .accessibilityLabel(side == .original ? tr("聚焦原稿") : tr("聚焦修订稿"))
                .help(side == .original ? tr("聚焦原稿 (⌥⌘←)") : tr("聚焦修订稿 (⌥⌘→)"))
                if sample { Text(tr("示例")).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button {
                    guard ready() else { return }
                    if model.paste(from: .general, side: side) { editor.focus() } else { noText = true }
                } label: {
                    Label(tr("粘贴"), systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(side == .original ? tr("粘贴原稿") : tr("粘贴修订稿"))
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            Divider()
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(side == .original ? tr("在这里输入原稿…") : tr("在这里输入修订稿…"))
                        .font(.system(size: 15)).foregroundStyle(.secondary)
                        .padding(.leading, 5).allowsHitTesting(false)
                }
                NativeTextPane(text: text, monospaced: false, label: editorLabel, inset: .zero, editor: editor) {
                    model.edit($0, side: side, replacingAll: editor.replacingAll)
                }
                .focused($focused)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 16)
            Divider()
            HStack {
                Text(text.utf8.count == 1 ? tr("1 字节") : tr("\(text.utf8.count) 字节")).monospacedDigit()
                Spacer()
                if text.utf8.count > DraftReview.byteLimit {
                    Label(tr("超出 128 KiB"), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                DraftFileButton(model: model, side: side, ready: ready)
            }
            .font(.callout).foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .frame(height: 38)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .workbenchPane(highlighted: focused)
    }
}

private struct DraftFileButton: View {
    @ObservedObject var model: DraftComparison
    let side: DraftComparison.Side
    let ready: () -> Bool
    @ViewState private var choosing = false
    @ViewState private var version: DraftComparison.FileVersion?
    @ViewState private var task: Task<Void, Never>?
    @ViewState private var failure: DraftFile.Failure?

    var body: some View {
        let title = side == .original ? tr("打开原稿 (⌘O)") : tr("打开修订稿 (⇧⌘O)")
        Button {
            guard model.readingFile == nil, ready() else { return }
            version = model.fileVersion
            choosing = true
        } label: {
            if model.readingFile == side {
                ProgressView().controlSize(.small).accessibilityLabel(tr("正在读取文件"))
            } else {
                Label(tr("打开文件…"), systemImage: "folder")
            }
        }
        .buttonStyle(.borderless)
        .disabled(model.readingFile != nil)
        .keyboardShortcut("o", modifiers: side == .original ? [.command] : [.shift, .command])
        .accessibilityLabel(model.readingFile == side ? tr("正在读取文件") : title)
        .help(title)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [
            .plainText, .sourceCode, .json, .xml, .commaSeparatedText, .tabSeparatedText, .yaml
        ]) { result in
            task = Task { @MainActor [version] in
                guard let version else { return }
                do {
                    try await model.openFile(try result.get(), side: side, at: version)
                    let editor = side == .original ? model.originalEditor : model.revisionEditor
                    editor.focus()
                } catch {
                    guard !Task.isCancelled, !model.hasReviewed(since: version), !(error is CancellationError),
                          (error as? CocoaError)?.code != .userCancelled else { return }
                    failure = error as? DraftFile.Failure ?? .unreadable
                }
            }
        }
        .onDisappear { task?.cancel() }
        .alert(tr("未导入文件"), isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) {
            Button(tr("好"), role: .cancel) {}
        } message: {
            if let failure { Text(failure.message) }
        }
    }
}
