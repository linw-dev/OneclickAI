import ApplicationServices
import Foundation

/// A write can reach the editor even if Accessibility times out or a paste
/// cannot be verified. Do not tell the user to repeat an uncertain write.
enum WriteBackOutcome: Equatable, Sendable {
    case notSent, confirmed, unconfirmed

    static func direct(_ status: AXError) -> Self {
        status == .success ? .confirmed : .unconfirmed
    }

    static func paste(_ dispatch: PasteDispatch, expected: String, readBack: () -> String?) -> Self {
        switch dispatch {
        case .notPosted:
            return .notSent
        case .posted(let restored):
            guard restored, let actual = readBack(), actual.utf8.elementsEqual(expected.utf8) else {
                return .unconfirmed
            }
            return .confirmed
        }
    }

    var message: String {
        switch self {
        case .notSent: tr("本次未发起写回，请检查选区或复制结果")
        case .confirmed: tr("上次写回已确认")
        case .unconfirmed: tr("上次写回未确认，请先核对原文")
        }
    }
}
