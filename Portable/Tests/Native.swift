// Native reference for the portable reviewer. Each input record is two
// base64 fields separated by a tab so invalid UTF-8 can be tested directly.
import Foundation

@main
struct Native {
    private struct Span: Encodable {
        let offset: Int
        let length: Int

        init(_ slice: Substring, preview: NSRange) throws {
            // Foundation performs a second, independent UTF-16 conversion.
            let native = NSRange(slice.startIndex..<slice.endIndex, in: slice.base)
            guard native == preview else { throw Check.nativeSpan }
            offset = native.location
            length = native.length
        }
    }

    private struct Edit: Encodable {
        let line: Int
        let original: Span
        let revision: Span
        let flags: [String]
    }

    private struct Report: Encodable {
        let unit = "utf16"
        let grouped: Bool
        let flagged: Int
        let edits: [Edit]
    }

    private struct Expected: Encodable {
        let report: Report
        let moves: [[Int]]
    }

    private enum Check: String, Error {
        case invalidFrame, nativeSpan, previewText, editOrder, unknownFlag, moveConflict
    }

    private static func reference(_ row: String) async throws -> Expected? {
        let fields = row.split(separator: "\t", omittingEmptySubsequences: false)
        guard fields.count == 2,
              let left = Data(base64Encoded: String(fields[0])),
              let right = Data(base64Encoded: String(fields[1])) else { throw Check.invalidFrame }
        // Keep a leading BOM and reject repaired UTF-8 on macOS 13 and 14 too.
        let old = String(decoding: left, as: UTF8.self)
        let new = String(decoding: right, as: UTF8.self)
        guard old.utf8.elementsEqual(left), new.utf8.elementsEqual(right),
              let result = try await DraftReview.compare(old, new) else { return nil }

        let all = Set(result.edits.indices)
        let before = result.preview(rejecting: all)
        let after = result.preview()
        guard before.text.utf8.elementsEqual(left), after.text.utf8.elementsEqual(right),
              before.ranges.count == result.edits.count, after.ranges.count == result.edits.count
        else { throw Check.previewText }

        var edits: [Edit] = []
        var flagged = 0
        for (id, edit) in result.edits.enumerated() {
            guard edit.id == id else { throw Check.editOrder }
            var flags: [String] = []
            if edit.details.contains(.number) { flags.append("number") }
            if edit.details.contains(.link) { flags.append("link") }
            guard edit.details.subtracting([.number, .link]).isEmpty else { throw Check.unknownFlag }
            if !flags.isEmpty { flagged += 1 }
            edits.append(try Edit(line: edit.line,
                                  original: Span(edit.original, preview: before.ranges[id]),
                                  revision: Span(edit.proposed, preview: after.ranges[id]),
                                  flags: flags))
        }
        var moves: [[Int]] = []
        for move in result.taskMoves {
            guard move.conflict(rejecting: all) == nil,
                  move.conflict(rejecting: []) == nil,
                  move.conflict(rejecting: [move.originalID]) == .duplicate,
                  move.conflict(rejecting: [move.proposedID]) == .missing
            else { throw Check.moveConflict }
            moves.append([move.originalID, move.proposedID])
        }
        return Expected(report: Report(grouped: result.grouped, flagged: flagged, edits: edits), moves: moves)
    }

    static func main() async {
        let encoder = JSONEncoder()
        while let row = readLine() {
            do {
                let value = try await reference(row)
                print(String(decoding: try encoder.encode(value), as: UTF8.self))
            } catch let error as Check {
                print("{\"fault\":\"\(error.rawValue)\"}")
            } catch {
                print("{\"fault\":\"unexpectedNativeError\"}")
            }
        }
    }
}
