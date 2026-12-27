import Foundation
import OneclickCore
import OneclickReview

let pipeline = TextPipeline([.cleanSpacing, .uniqueLines])
let result = try pipeline.apply(to: " green   tea\ngreen tea\n茶")
precondition(result == "green tea\n茶")
print(result)

let json = try TextTool.formatJSON.apply(to: #"{"n":1e9000,"n":-0}"#)
precondition(json == "{\n  \"n\": 1e9000,\n  \"n\": -0\n}")
print(json)

// The parser finds the trailing comma when it reaches the closing bracket.
// The tea emoji occupies four UTF-8 bytes and two UTF-16 code units.
do {
    _ = try TextTool.formatJSON.apply(to: #"["🍵",]"#)
    preconditionFailure("Expected a trailing comma")
} catch let issue as JSONIssue {
    precondition(issue.reason == .trailingComma)
    precondition(issue.utf8Offset == 8 && issue.utf16Offset == 6)
    print("Invalid JSON example — \(issue)")
}

// Check moved tasks with exactly the IDs used for the preview.
let before = "09:00 Lights\n10:00 Sound\n11:00 Seating"
let after = "09:00 Seating\n10:00 Lights\n11:00 Sound"
guard let schedule = try await DraftReview.compare(before, after) else {
    fatalError("A draft exceeded the review limit")
}
let moves = schedule.taskMoves
let rejected: Set<Int> = [0]
let mixed = schedule.preview(rejecting: rejected)
precondition(mixed.text == "09:00 Lights\n10:00 Lights\n11:00 Sound")
let missing = moves.filter { $0.conflict(rejecting: rejected) == .missing }
let repeated = moves.filter { $0.conflict(rejecting: rejected) == .duplicate }
precondition(missing.count == 1 && repeated.count == 1)
precondition(missing[0].originalID == 2 && missing[0].proposedID == 0)
precondition(repeated[0].originalID == 0 && repeated[0].proposedID == 1)

// Accept the wording change but keep the original time.
let review = try await DraftReview.compare("Send the draft at 15:00.", "Share the draft at 16:00.")
guard let review else { fatalError("A draft exceeded the review limit") }
let keep = Set(review.edits.filter { $0.details.contains(.number) }.map(\.id))
let accepted = review.preview(rejecting: keep)
precondition(accepted.text == "Share the draft at 15:00.")
precondition(accepted.ranges.count == review.edits.count)
// Each range uses UTF-16 offsets in this preview. Recompute it after a decision.
for edit in review.edits {
    guard let range = Range(accepted.ranges[edit.id], in: accepted.text) else {
        preconditionFailure("Invalid preview range")
    }
    let expected = keep.contains(edit.id) ? edit.original : edit.proposed
    precondition(accepted.text[range].utf8.elementsEqual(expected.utf8))
}
print(accepted.text)
