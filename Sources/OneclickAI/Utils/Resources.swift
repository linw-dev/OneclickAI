import Foundation

private final class OneclickResourceAnchor {}

extension Bundle {
    static let oneclick: Bundle = {
        let name = "OneclickAI_OneclickAI"
        if let url = Bundle.main.url(forResource: name, withExtension: "bundle"),
           let packaged = Bundle(url: url) { return packaged }
        #if DEBUG
        return .module
        #else
        // A SwiftPM test runner can host this code in a separate test bundle.
        // Check its resources before looking beside the built product. Older
        // generated .module accessors embed absolute build paths in Release.
        let host = Bundle(for: OneclickResourceAnchor.self)
        if let url = host.url(forResource: name, withExtension: "bundle"),
           let embedded = Bundle(url: url) { return embedded }
        let products = host.bundleURL.pathExtension == "xctest"
            ? host.bundleURL.deletingLastPathComponent() : Bundle.main.bundleURL
        return Bundle(url: products.appendingPathComponent(name + ".bundle")) ?? .main
        #endif
    }()
}
