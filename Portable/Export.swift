import Foundation

/// Share the native currency list and CLI review interface with the browser.
/// Only the build host links Foundation. Compile this utility outside SwiftPM.
@main
enum Export {
    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        func save(_ text: String, _ name: String) throws {
            try text.write(to: directory.appendingPathComponent(name), atomically: false, encoding: .utf8)
        }
        let codes = Set(Locale.Currency.isoCurrencies.map(\.identifier)).sorted()
        precondition(codes.contains("USD") && codes.contains("CNY"))
        precondition(codes.allSatisfy { $0.utf8.count == 3 && $0.utf8.allSatisfy { (65...90).contains($0) } })
        try save("""
            extension ReviewDetails {
                static let currencyCodes: Set<String> = \(codes)
            }
            """, "Currencies.swift")
        try save(ReviewPage.interface, "review.html")
        try save(ReviewPage.style, "review.css")
        try save(ReviewPage.controller, "review.js")
    }
}
