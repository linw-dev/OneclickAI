import Foundation
import Testing
@testable import OneclickAI

@Test func packagedLocalization() {
    let label = String(localized: "progress.processing", bundle: .oneclick)
    #expect(["Processing", "处理中"].contains(label))
}
