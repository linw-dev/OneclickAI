import OneclickReview
import SwiftUI
import UniformTypeIdentifiers

/// A sheet can outlive the editor or even the review that presented it.
/// Keep one cancellable request, never the last URL or the last saved text.
@MainActor
final class ReviewSave: NSObject, ObservableObject {
    enum Source: Equatable {
        case preview(ObjectIdentifier), final(Int)

        var label: String {
            switch self {
            case .preview: tr("保存预览副本…")
            case .final: tr("保存成稿副本…")
            }
        }

        var help: String {
            switch self {
            case .preview: tr("将当前勾选的预览另存为 UTF-8 纯文本 (⌘S)")
            case .final: tr("将完整成稿另存为 UTF-8 纯文本 (⌘S)")
            }
        }

        var filename: String {
            switch self {
            case .preview: tr("OneclickAI 预览.txt")
            case .final: tr("OneclickAI 成稿.txt")
            }
        }

        var message: String {
            switch self {
            case .preview: tr("仅将当前预览保存为未加密的 UTF-8 纯文本。请选择可信的本机文件夹，不会覆盖已有文件。")
            case .final: tr("将完整成稿保存为未加密的 UTF-8 纯文本。请选择可信的本机文件夹，不会覆盖已有文件。")
            }
        }
    }

    enum Choice { case cancel, file(URL), failed }
    typealias Choose = @MainActor (NSWindow, Source, @escaping @MainActor (Choice) -> Void) -> (@MainActor () -> Void)

    static func choose(in window: NSWindow, source: Source,
                       completion: @escaping @MainActor (Choice) -> Void) -> @MainActor () -> Void {
        guard window.isVisible, window.isKeyWindow else { completion(.cancel); return {} }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.allowsOtherFileTypes = false
        panel.canSelectHiddenExtension = false
        panel.isExtensionHidden = false
        panel.showsTagField = false
        panel.title = source.label
        panel.nameFieldStringValue = source.filename
        panel.message = source.message
        panel.prompt = tr("保存副本")
        panel.beginSheetModal(for: window) { [weak panel] response in
            let url = response == .OK ? panel?.url : nil
            panel?.orderOut(nil)
            if let url { completion(.file(url)) }
            else { completion(response == .cancel ? .cancel : .failed) }
        }
        // The owner retains the panel only until completion or dismissal.
        return { panel.cancel(nil) }
    }

    @MainActor private final class Request {
        let text: String
        let valid: @MainActor @Sendable () -> Bool
        init(_ text: String, valid: @escaping @MainActor @Sendable () -> Bool) {
            self.text = text
            self.valid = valid
        }
    }

    @Published private var pending: Request?
    @Published private var writer: Task<Void, Never>?
    @Published var failure: ReviewCopyFile.Failure?
    @Published var feedback = ResultCopyFeedback<Source>()
    private var cancelPanel: (@MainActor () -> Void)?
    var blocksCommands: Bool { pending != nil || failure != nil }
    var writing: Bool { writer != nil }

    func begin(_ source: Source, text: String, in field: NSTextView, choose: Choose,
               current: @escaping @MainActor @Sendable () -> Bool) {
        guard !blocksCommands, !text.isEmpty, let window = field.window, window.attachedSheet == nil,
              !window.isVisible || window.isKeyWindow else { return }
        let request = Request(text) { [weak window, weak field] in
            guard let window, let field, field.window === window, !field.isHiddenOrHasHiddenAncestor,
                  !field.hasMarkedText(), current() else { return false }
            return WorkbenchText.equal(WorkbenchText.snapshot(field.string), text)
        }
        guard request.valid() else { return }
        pending = request
        feedback.invalidateUnlessCurrent(nil)
        for owner in [window, window.sheetParent].compactMap({ $0 }) {
            NotificationCenter.default.addObserver(self, selector: #selector(closing(_:)),
                                                   name: NSWindow.willCloseNotification, object: owner)
        }
        let stop = choose(window, source) { [weak self, weak request] choice in
            guard let self, let request, self.pending === request, !self.writing else { return }
            self.cancelPanel = nil
            switch choice {
            case .cancel: self.finish()
            case .failed: self.finish(.write)
            case .file(let url):
                guard request.valid() else { self.finish(); return }
                self.writer = Task { [weak self] in
                    do {
                        try await ReviewCopyFile.save(request.text, to: url, whileCurrent: request.valid)
                        guard let self, self.pending === request else { return }
                        self.feedback.record(source, succeeded: request.valid())
                        self.finish()
                    } catch {
                        guard let self, self.pending === request else { return }
                        self.finish(error as? ReviewCopyFile.Failure ?? .write)
                    }
                }
            }
        }
        if pending === request, !writing { cancelPanel = stop }
    }

    private func finish(_ error: ReviewCopyFile.Failure? = nil) {
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
        if let error { failure = error }
        writer = nil
        pending = nil
    }

    @objc private func closing(_ note: Notification) { cancel() }

    func cancel() {
        guard pending != nil else { return }
        let stop = cancelPanel
        cancelPanel = nil
        writer?.cancel()
        finish()
        stop?()
    }
}

/// Two supported drafts can produce a larger text after mixing choices.
/// The review entry limit never truncates the saved file or disables Save.
struct ReviewSizeNotice: View {
    // Canonically equivalent spellings can straddle the UTF-8 import limit.
    private let oversized: Bool

    init(text: String) { oversized = text.utf8.count > DraftReview.byteLimit }

    var body: some View {
        if oversized {
            Divider()
            Text(tr("超过 128 KiB。可完整保存，再次对比时请分段。"))
                .font(.caption)
                .foregroundStyle(Color.reviewContext)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
        }
    }
}

struct ReviewSaveButton: View {
    @ObservedObject var saving: ReviewSave
    let source: ReviewSave.Source
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let saved = saving.feedback.confirmed == source
        let icon = saved ? "checkmark" : (saving.writing ? "clock" : "square.and.arrow.down")
        let status = saved ? tr("已保存副本") : (saving.writing ? tr("正在保存…") : "")
        Button {
            if enabled { action() }
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    Image(systemName: icon).frame(width: 16)
                    ZStack {
                        Text(tr("保存副本…")).opacity(status.isEmpty ? 1 : 0)
                        Text(tr("已保存副本")).opacity(saved ? 1 : 0)
                        Text(tr("正在保存…")).opacity(saving.writing ? 1 : 0)
                    }
                }.fixedSize()
                HStack(spacing: 4) {
                    Image(systemName: icon).frame(width: 16)
                    Text(verbatim: "⌘S").foregroundStyle(Color.reviewContext)
                }.fixedSize()
                Image(systemName: icon).frame(width: 20).fixedSize()
            }
        }
        .keyboardShortcut("s", modifiers: .command)
        .help(source.help)
        .accessibilityLabel(source.label)
        .accessibilityValue(status)
        .accessibilityHint(source.help)
        .disabled(saving.blocksCommands)
        .resultCopyFeedback($saving.feedback, revision: source)
        .onDisappear { saving.cancel() }
        .onChange(of: enabled) { if !$0 { saving.cancel() } }
        .alert(tr("未能保存副本"), isPresented: Binding(
            get: { saving.failure != nil },
            set: { if !$0 { saving.failure = nil } }
        ), presenting: saving.failure) { _ in
            Button(tr("好"), role: .cancel) {}
        } message: { Text($0.message) }
    }
}
