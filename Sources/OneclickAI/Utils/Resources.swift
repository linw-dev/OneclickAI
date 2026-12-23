import Foundation

extension Bundle {
    // SwiftPM 6.0 looks next to the binary. A packaged macOS app keeps bundles in Resources.
    static let oneclick: Bundle = {
        if let url = Bundle.main.url(forResource: "OneclickAI_OneclickAI", withExtension: "bundle"),
           let packaged = Bundle(url: url) { return packaged }
        #if DEBUG
        return .module
        #else
        // Older SwiftPM accessors embed absolute build directories.
        let sibling = Bundle.main.bundleURL.appendingPathComponent("OneclickAI_OneclickAI.bundle")
        return Bundle(url: sibling) ?? .main
        #endif
    }()
}
