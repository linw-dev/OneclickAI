import Foundation

// The v1.1.0 source used the app's error type. Provide the only case it
// references so both versions can be compiled with identical optimization flags.
#if LEGACY
enum AIServiceError: Error { case message(String) }
#else
typealias LocalTextAction = TextTool
extension TextTool {
    func transform(_ input: String) throws -> String { try apply(to: input) }
}
#endif

@main
enum BenchmarkText {
    static func main() throws {
        let rows = 10_000
        let spaces = (1...rows).map { "   Draft   \($0)    •   提案    🚀    " }.joined(separator: "\r\n")
        let prose = String(repeating: "  Design notes for\nFriday's review.\n请把设计稿发给\n所有评委。\n\n", count: rows / 5)
        let list = (1...rows).map { "任务 \($0 % 1000) • Design \(($0 % 1000) * 2)" }.joined(separator: "\n")
        let json = "[" + Array(repeating: #"{"name":"示例😃","key":1.234567891234567891,"a":[1,2,3]}"#, count: rows / 2).joined(separator: ",") + "]"
        let cases: [(LocalTextAction, String)] = [
            (.cleanSpacing, spaces), (.joinLines, prose), (.uniqueLines, list), (.formatJSON, json),
        ]
        for (action, source) in cases {
            let reference = try action.transform(source)
            if let arg = CommandLine.arguments.dropFirst().first {
                try Data(reference.utf8).write(to: URL(fileURLWithPath: arg + "-" + String(describing: action)))
            }
            var durations = [Double]()
            for _ in 0..<21 {
                let start = DispatchTime.now().uptimeNanoseconds
                let result = try action.transform(source)
                let elapsed = DispatchTime.now().uptimeNanoseconds - start
                guard reference.utf8.elementsEqual(result.utf8) else { fatalError("mismatch") }
                durations.append(Double(elapsed) / 1e6)
            }
            let ordered = durations.sorted()
            print("\(String(describing: action)) \(source.utf8.count) → \(reference.utf8.count) | median \(ordered[10]) ms | p95 \(ordered[19]) ms")
        }
    }
}
