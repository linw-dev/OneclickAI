import Foundation

/// Generate every outcome with OneclickReview. The web page only selects
/// an outcome and highlights Swift's UTF-16 ranges in the returned text.
private struct Sample: Encodable {
    struct Edit: Encodable {
        let original: String
        let proposed: String
        let flag: String?
        let time: String?
    }

    struct TaskWarning: Encodable {
        let missing: String
        let duplicate: String
        let checkID: Int
    }

    struct Preview: Encodable {
        let text: String
        let ranges: [[Int]]
        let warning: TaskWarning?
    }

    let edits: [Edit]
    let previews: [Preview]

    init(_ original: String, _ proposal: String, keeping value: String? = nil) async throws {
        guard let review = try await DraftReview.compare(original, proposal) else {
            fatalError("Sample exceeds the review limit")
        }
        precondition(!review.grouped && (2...3).contains(review.edits.count))
        let moves = review.taskMoves
        let times = ["09:00", "10:00", "11:00"]
        let changes = review.edits.map { edit in
            let flag = edit.details.contains(.link) ? "link" : edit.details.contains(.number) ? "number" : nil
            let time = value == nil ? times[edit.line - 1] : nil
            return Edit(original: String(edit.original), proposed: String(edit.proposed), flag: flag, time: time)
        }
        if let value {
            precondition(changes.filter { $0.flag != nil }.map(\.original) == [value] && moves.isEmpty)
        } else {
            precondition(changes.allSatisfy { $0.flag == nil } && moves.count == 3)
            precondition(changes.map { $0.time! + " " + $0.original }.joined(separator: "\n") == original)
            precondition(changes.map { $0.time! + " " + $0.proposed }.joined(separator: "\n") == proposal)
        }
        edits = changes
        previews = (0..<(1 << changes.count)).map { mask in
            let keep = Set(changes.indices.filter { mask & (1 << $0) != 0 })
            let result = review.preview(rejecting: keep)
            precondition(result.ranges.count == changes.count)
            for (i, range) in result.ranges.enumerated() {
                let expected = keep.contains(i) ? changes[i].original : changes[i].proposed
                let slice = (result.text as NSString).substring(with: range)
                precondition(!expected.isEmpty && slice.utf8.elementsEqual(expected.utf8))
            }
            let missing = moves.filter { $0.conflict(rejecting: keep) == .missing }
            let duplicate = moves.filter { $0.conflict(rejecting: keep) == .duplicate }
            var warning: TaskWarning?
            if value == nil, !keep.isEmpty, keep.count < changes.count {
                // A three-way rotation has exactly one missing task and one duplicate
                // for each mixed choice. Confirm both against the rendered schedule.
                precondition(missing.count == 1 && duplicate.count == 1)
                let task = missing[0]
                let lost = changes[task.originalID].original
                let repeated = changes[duplicate[0].originalID].original
                precondition(!result.text.contains(lost) && result.text.components(separatedBy: repeated).count == 3)
                // Focus the one checkbox that can recover the missing task
                // without losing a different one. The visitor chooses whether to toggle it.
                let id = keep.count == 1 ? task.proposedID : task.originalID
                let alternative = keep.symmetricDifference([id])
                precondition(moves.allSatisfy { $0.conflict(rejecting: alternative) == nil })
                warning = TaskWarning(missing: lost, duplicate: repeated, checkID: id)
            } else {
                precondition(missing.isEmpty && duplicate.isEmpty)
            }
            return Preview(text: result.text, ranges: result.ranges.map { [$0.location, $0.length] }, warning: warning)
        }
        precondition(previews.first!.text.utf8.elementsEqual(proposal.utf8))
        precondition(previews.last!.text.utf8.elementsEqual(original.utf8))
    }
}

@main
private struct Examples {
    static func main() async throws {
        let samples = try await [
            "en": [
                "meeting": Sample(
                    "Please send the draft ahead of Friday’s review.\n\nThe meeting starts at 15:00 in the studio.",
                    "Please share the draft before Friday’s review.\n\nThe meeting starts at 16:00 in the studio.",
                    keeping: "15:00"),
                "price": Sample(
                    "Please send the final estimate.\n\nThe total is $24.50 including tax.",
                    "Please share the final quote.\n\nThe total is $42.50 including tax.",
                    keeping: "24.50"),
                "link": Sample(
                    "Send the updated agenda.\n\nOpen https://go.test/a for the notes.",
                    "Share the latest agenda.\n\nOpen https://go.test/b for the notes.",
                    keeping: "https://go.test/a"),
                "units": Sample(
                    "Please send the setup guide.\n\nSet the room to 20°C.",
                    "Please share the setup guide.\n\nSet the room to 20°F.",
                    keeping: "20°C"),
                "tasks": Sample(
                    "09:00 Lights\n10:00 Sound\n11:00 Seating",
                    "09:00 Seating\n10:00 Lights\n11:00 Sound")
            ],
            "zh": [
                "meeting": Sample(
                    "请在周五的设计评审前，把原型发送给团队。\n\n会议定在 15:00，地点在一楼会议室。",
                    "请在周五的设计评审前，把原型分享给团队。\n\n会议定在 16:00，地点在一楼会议室。",
                    keeping: "15:00"),
                "price": Sample(
                    "请把最终报价发送给客户。\n\n含税总价为 248.00 元。",
                    "请把最终报价分享给客户。\n\n含税总价为 284.00 元。",
                    keeping: "248.00"),
                "link": Sample(
                    "请将最新的议程发送给同事。\n\n会议记录见 https://go.test/a。",
                    "请将最新的议程分享给同事。\n\n会议记录见 https://go.test/b。",
                    keeping: "https://go.test/a"),
                "units": Sample(
                    "请把布展指南发送给场馆。\n\n展厅温度设为 20°C。",
                    "请把布展指南分享给场馆。\n\n展厅温度设为 20°F。",
                    keeping: "20°C"),
                "tasks": Sample(
                    "09:00 灯光\n10:00 音响\n11:00 座位",
                    "09:00 座位\n10:00 灯光\n11:00 音响")
            ]
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        FileHandle.standardOutput.write(try encoder.encode(samples))
    }
}
