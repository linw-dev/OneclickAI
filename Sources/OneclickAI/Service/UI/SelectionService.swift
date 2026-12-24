import AppKit

/// macOS supplies a private pasteboard for a Services menu invocation. Import
/// exactly the provided text, with no global clipboard or Accessibility fallback.
@MainActor
final class SelectionService: NSObject {
    private let deliver: (String) -> Bool

    init(deliver: @escaping (String) -> Bool) {
        self.deliver = deliver
    }

    @objc(openSelection:userData:error:)
    func openSelection(
        _ board: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        guard let text = board.string(forType: .string), !text.isEmpty else {
            error.pointee = tr("请选择文本后再打开 OneclickAI。") as NSString
            return
        }
        if !deliver(text) {
            error.pointee = tr("选区未导入。请先完成工作台中的审阅、文件导入、生成或输入法选字，再重试。") as NSString
        }
    }
}
