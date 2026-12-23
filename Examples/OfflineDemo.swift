import OneclickCore

let pipeline = TextPipeline([.cleanSpacing, .uniqueLines])
let result = try pipeline.apply(to: " green   tea\ngreen tea\n茶")
precondition(result == "green tea\n茶")
print(result)

let json = try TextTool.formatJSON.apply(to: #"{"n":1e9000,"n":-0}"#)
precondition(json == "{\n  \"n\": 1e9000,\n  \"n\": -0\n}")
print(json)
