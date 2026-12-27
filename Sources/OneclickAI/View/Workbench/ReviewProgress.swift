import SwiftUI

/// The window keeps only choices. Each presentation owns the draft
/// snapshots and a fresh identity, including when the version is unchanged.
@MainActor
final class ReviewProgress: ObservableObject {
    @MainActor struct Request: Identifiable {
        let id = UUID()
        let version: Int
        let input: String
        let result: String
        let monospaced: Bool
        fileprivate let owner: ReviewProgress

        var isCurrent: Bool { owner.isCurrent(self) }
        var bookmark: DraftReviewSession.Bookmark? { isCurrent ? owner.bookmark : nil }

        func remember(_ bookmark: DraftReviewSession.Bookmark?) {
            if isCurrent { owner.remember(bookmark) }
        }

        func finish() {
            if isCurrent { owner.active = nil }
        }
    }

    private var active: UUID?
    private(set) var bookmark: DraftReviewSession.Bookmark?
    @Published private(set) var canResume = false

    func begin(version: Int, input: String, result: String, monospaced: Bool = false) -> Request {
        let request = Request(version: version, input: input, result: result, monospaced: monospaced, owner: self)
        active = request.id
        return request
    }

    func isCurrent(_ request: Request) -> Bool { active == request.id }

    private func remember(_ bookmark: DraftReviewSession.Bookmark?) {
        self.bookmark = bookmark
        // Navigating the review shouldn't redraw the underlying workbench.
        if canResume != (bookmark != nil) { canResume = bookmark != nil }
    }

    // A repeated paste can arrive while a sheet is being presented.
    // Forget the saved choices without stranding its pending request.
    func clearBookmark() { remember(nil) }

    func invalidate() {
        active = nil
        clearBookmark()
    }
}

struct ReviewButton: View {
    @ObservedObject var progress: ReviewProgress
    var comparing = false
    var supported = true
    let action: () -> Void

    private var hint: String {
        if !supported { return tr("审阅适用于不超过 128 KiB 的原文和结果。") }
        return progress.canResume ? tr("从上次的勾选和位置继续 (⇧⌘D)") : tr("逐处选择要保留的改动 (⇧⌘D)")
    }

    var body: some View {
        let resume = progress.canResume
        Button(action: action) {
            if comparing {
                Label(resume ? tr("继续审阅  ⇧⌘D") : tr("审阅改动  ⇧⌘D"), systemImage: "checklist")
            } else {
                let title = resume ? tr("继续审阅") : tr("审阅")
                ViewThatFits(in: .horizontal) {
                    Label(title, systemImage: "checklist").fixedSize()
                    Text(title).fixedSize()
                    Image(systemName: "checklist")
                }
            }
        }
        .accessibilityLabel(resume ? tr("继续审阅") : tr("审阅改动"))
        .keyboardShortcut("d", modifiers: [.command, .shift])
        .help(hint)
        .disabled(!supported)
    }
}
