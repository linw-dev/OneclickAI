import Foundation

// Compile the production parser alone with the same options for both releases.
enum AIServiceError: Error { case message(String), invalidResponse, emptyResponse }
func tr(_ message: String) -> String { message }

@main
enum BenchmarkStream {
    struct Fixture {
        let name: String
        let chunk: String
        let count: Int
        let interval: Int
        let structured: Bool
    }

    static func main() throws {
        let cases = [
            Fixture(name: "short", chunk: "Review. ", count: 128, interval: 40, structured: true),
            Fixture(name: "mixed", chunk: "评审 🌱\n", count: 512, interval: 40, structured: true),
            Fixture(name: "long", chunk: "Review 设计稿 · \"v2\"\n", count: 2_048, interval: 40, structured: true),
            Fixture(name: "burst", chunk: "Review. ", count: 2_048, interval: 5, structured: true),
            Fixture(name: "plain", chunk: "Review 设计稿 · \"v2\"\n", count: 2_048, interval: 40, structured: false),
        ]
        for fixture in cases { try measure(fixture) }
    }

    static func measure(_ fixture: Fixture) throws {
        let literal = String(decoding: try JSONEncoder().encode(fixture.chunk), as: UTF8.self)
        let escaped = String(literal.dropFirst().dropLast())
        let events = try (0..<fixture.count).map { index in
            var delta = fixture.structured ? escaped : fixture.chunk
            if fixture.structured && index == 0 { delta = #"{"transformed_text":""# + delta }
            if fixture.structured && index == fixture.count - 1 { delta += #""}"# }
            let data = try JSONSerialization.data(withJSONObject: ["choices": [["delta": ["content": delta]]]])
            return "data: " + String(decoding: data, as: UTF8.self)
        }
        let answer = String(repeating: fixture.chunk, count: fixture.count)

        // Keep the most recent snapshot alive until its replacement as the UI
        // would. Validate every UTF-8 byte outside the timed repetitions.
        func replay(verify: Bool) throws -> (Int, Int) {
            var stream = CompletionStream(structured: fixture.structured)
            var last = ""
            var frames = 0
            var consumed = 0
            var expected = ""
            var next = 0
            for (index, event) in events.enumerated() {
                let ms = index * fixture.interval
                if verify { expected += fixture.chunk }
                switch try stream.receive(event, elapsed: .milliseconds(ms)) {
                case .preview(let value):
                    if verify {
                        precondition(ms >= next && value.utf8.elementsEqual(expected.utf8))
                        next = ms + 33
                    }
                    frames += 1
                    consumed += last.utf8.count
                    last = value
                case .skip: if verify { precondition(ms < next) }
                case .done: fatalError("Premature stream end")
                }
            }
            let end = try stream.receive("data: [DONE]")
            let result = try stream.finish()
            precondition(end == .done && result.text.utf8.elementsEqual(answer.utf8))
            return (frames, consumed + last.utf8.count)
        }

        let check = try replay(verify: true)
        var timings = [Double]()
        for _ in 0..<7 {
            let start = DispatchTime.now().uptimeNanoseconds
            let result = try replay(verify: false)
            timings.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
            precondition(result == check)
        }
        print("\(fixture.name) \(answer.utf8.count) B | \(events.count) events, \(check.0) frames | median \(timings.sorted()[3]) ms")
    }
}
