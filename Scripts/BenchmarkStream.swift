import Foundation
#if canImport(Darwin)
import Darwin
#endif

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
        var retain = 1
    }

    static func main() throws {
        let cases = [
            Fixture(name: "short", chunk: "Review. ", count: 128, interval: 40, structured: true),
            Fixture(name: "mixed", chunk: "评审 🌱\n", count: 512, interval: 40, structured: true),
            Fixture(name: "long", chunk: "Review 设计稿 · \"v2\"\n", count: 2_048, interval: 40, structured: true),
            Fixture(name: "burst", chunk: "Review. ", count: 2_048, interval: 5, structured: true),
            Fixture(name: "plain", chunk: "Review 设计稿 · \"v2\"\n", count: 2_048, interval: 40, structured: false),
        ]
        let args = CommandLine.arguments.dropFirst()
        if args.isEmpty {
            for fixture in cases { try measure(fixture, csv: false) }
            return
        }

        // Change only the number of outstanding previews in these three
        // runs. A slow consumer can keep multiple generations alive.
        let mixed = "Review 设计稿 · \"v2\"\n"
        let retained = (0...2).map {
            Fixture(name: "held_\($0)", chunk: mixed, count: 16_384, interval: 40, structured: true, retain: $0)
        }
        let extended = cases + retained + [
            Fixture(name: "plain_held", chunk: mixed, count: 16_384, interval: 40, structured: false),
            Fixture(name: "burst_held", chunk: mixed, count: 16_384, interval: 5, structured: true),
            Fixture(name: "large_delta", chunk: String(repeating: "Friday. ", count: 1_024),
                    count: 256, interval: 40, structured: false),
        ]
        if args.elementsEqual(["--list"]) {
            for item in extended { print(item.name) }
            return
        }
        guard args.count == 2, args.first == "--csv", let item = extended.first(where: { $0.name == args.last }) else {
            fatalError("Expected --list or --csv FIXTURE")
        }
        try measure(item, csv: true)
    }

    // Don't keep autoreleased Foundation objects from previous replies
    // alive for the whole benchmark. A single long reply is still one run.
    private static func scoped<T>(_ work: () throws -> T) rethrows -> T {
        #if canImport(ObjectiveC)
        return try autoreleasepool(invoking: work)
        #else
        return try work()
        #endif
    }

    static func measure(_ fixture: Fixture, csv: Bool) throws {
        let literal = String(decoding: try JSONEncoder().encode(fixture.chunk), as: UTF8.self)
        let escaped = String(literal.dropFirst().dropLast())
        // Encode the three possible deltas once. Building thousands of
        // Foundation dictionaries would dominate the process peak.
        func event(_ delta: String) throws -> [UInt8] {
            let data = try JSONSerialization.data(withJSONObject: ["choices": [["delta": ["content": delta]]]])
            return Array("data: ".utf8) + data
        }
        let payload = fixture.structured ? escaped : fixture.chunk
        let body = try event(payload)
        let first = try fixture.structured ? event(#"{"transformed_text":""# + payload) : body
        let last = try fixture.structured ? event(payload + #""}"#) : body
        precondition(fixture.count >= 2)
        let events = (0..<fixture.count).map { i in
            String(decoding: i == 0 ? first : (i == fixture.count - 1 ? last : body), as: UTF8.self)
        }
        let answer = String(repeating: fixture.chunk, count: fixture.count)
        let raw = fixture.structured
            ? #"{"transformed_text":""# + String(repeating: escaped, count: fixture.count) + #""}"# : answer
        let done = "data: [DONE]"

        // Check all preview bytes once, then check both the decoded and raw
        // final text after stopping the clock in every timed repetition.
        func replay(verify: Bool) throws -> (frames: Int, bytes: Int, text: String, raw: String) {
            var stream = CompletionStream(structured: fixture.structured)
            var last = "", previous = ""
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
                    consumed += value.utf8.count
                    withExtendedLifetime((last, previous)) {}
                    if fixture.retain == 2 { previous = last }
                    if fixture.retain >= 1 { last = value }
                case .skip: if verify { precondition(ms < next) }
                case .done: fatalError("Premature stream end")
                }
            }
            let end = try stream.receive(done)
            let result = try stream.finish()
            precondition(end == .done)
            return (frames, consumed, result.text, result.raw)
        }

        let check: (frames: Int, bytes: Int) = try scoped {
            let verified = try replay(verify: true)
            precondition(verified.text.utf8.elementsEqual(answer.utf8) && verified.raw.utf8.elementsEqual(raw.utf8))
            return (verified.frames, verified.bytes)
        }
        let warmups = csv ? 3 : 0
        var timings = [UInt64]()
        for i in 0..<(warmups + (csv ? 21 : 7)) {
            let start = DispatchTime.now().uptimeNanoseconds
            let result = try scoped { try replay(verify: false) }
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            precondition(result.frames == check.frames && result.bytes == check.bytes)
            precondition(result.text.utf8.elementsEqual(answer.utf8) && result.raw.utf8.elementsEqual(raw.utf8))
            if i >= warmups { timings.append(elapsed) }
        }
        timings.sort()
        if csv {
            let input = events.reduce(done.utf8.count) { $0 + $1.utf8.count }
            var peak = ""
            #if canImport(Darwin)
            var usage = rusage()
            if getrusage(RUSAGE_SELF, &usage) == 0, usage.ru_maxrss >= 1_024 {
                peak = String(usage.ru_maxrss / 1_024)
            }
            #endif
            print("stream_\(fixture.name),\(input),21,\(timings[10]),\(timings[19]),,\(peak)")
        } else {
            let ms = Double(timings[3]) / 1e6
            print("\(fixture.name) \(answer.utf8.count) B | \(events.count) events, \(check.frames) frames | median \(ms) ms")
        }
    }
}
