import Foundation
import OneclickCore

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// A UTF-8 filter for shell pipes, Shortcuts and Automator. No file names,
/// credentials or selected text are accepted as command-line arguments.
@main
struct Oneclick {
    static let usage = """
    Usage: oneclick TOOL [TOOL ...] < input.txt > result.txt
    Read UTF-8 from standard input. Run each tool in order, entirely offline.

      join-lines      Rejoin wrapped prose. Keep paragraphs and list breaks.
      unique-lines    Keep the first occurrence of each line, in order.
      clean-spacing   Trim and collapse horizontal spaces. Keep line breaks.
      format-json     Validate and indent JSON without converting numbers.

    Examples:
      printf 'red   tea\\nred tea\\n' | oneclick clean-spacing unique-lines
      oneclick format-json < response.json
    """

    static func main() {
        let args = CommandLine.arguments.dropFirst()
        if args == ["--help"] || args == ["-h"] {
            print(usage)
            return
        }
        let tools = args.compactMap(TextTool.init(rawValue:))
        guard !tools.isEmpty, tools.count == args.count else {
            fail(usage, code: 64)
        }
        guard isatty(STDIN_FILENO) == 0 else {
            fail("Pipe UTF-8 text into oneclick, or use < input.txt. Run oneclick --help for examples.", code: 64)
        }
        do {
            let input = try readInput()
            let output = try TextPipeline(tools).apply(to: input)
            // Do not add a trailing newline or emit partial JSON on failure.
            try FileHandle.standardOutput.write(contentsOf: Data(output.utf8))
        } catch let issue as JSONIssue {
            fail("Invalid JSON. \(issue)", code: 65)
        } catch {
            fail("Could not read or write the text stream.", code: 74)
        }
    }

    static func readInput() throws -> String {
        var data = Data()
        let limit = 64 * 1_024 * 1_024
        while let chunk = try FileHandle.standardInput.read(upToCount: 64 * 1_024), !chunk.isEmpty {
            guard data.count <= limit - chunk.count else {
                fail("Input exceeds 64 MiB. Split the input before running oneclick.", code: 65)
            }
            data.append(chunk)
        }
        guard let input = String(data: data, encoding: .utf8) else {
            fail("Expected UTF-8 text on standard input.", code: 65)
        }
        return input
    }

    static func fail(_ message: String, code: Int32) -> Never {
        try? FileHandle.standardError.write(contentsOf: Data("oneclick: \(message)\n".utf8))
        exit(code)
    }
}
