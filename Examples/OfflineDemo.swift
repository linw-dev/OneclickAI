import OneclickCore
import OneclickReview

let pipeline = TextPipeline([.cleanSpacing, .uniqueLines])
let result = try pipeline.apply(to: " green   tea\ngreen tea\n茶")
precondition(result == "green tea\n茶")
print(result)

let json = try TextTool.formatJSON.apply(to: #"{"n":1e9000,"n":-0}"#)
precondition(json == "{\n  \"n\": 1e9000,\n  \"n\": -0\n}")
print(json)

// Accept the wording change but keep the original time.
let review = try await DraftReview.compare("Send the draft at 15:00.", "Share the draft at 16:00.")
guard let review else { fatalError("A draft exceeded the review limit") }
let keep = Set(review.edits.filter { $0.details.contains(.number) }.map(\.id))
let accepted = review.preview(rejecting: keep)
precondition(accepted.text == "Share the draft at 15:00.")
print(accepted.text)
