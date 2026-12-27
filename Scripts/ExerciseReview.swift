import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Exercise public review operations in one process. No AppKit or user files.
/// Rebuild a mixed preview independently from original UTF-16 ranges and
/// changed slices so drift in the highlighted locations fails the run.
@main
struct ExerciseReview {
    enum Failure: Error { case comparison(Int), range(Int), details(Int), cancellation(Int) }

    private static func drafts(_ step: Int) -> (String, String) {
        let breaks = ["\n", "\r\n", "\r", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}"]
        // Rotate the separator even for patterns that recur every 80 steps.
        let line = breaks[(step + step / 10 + step / 80) % breaks.count]
        let word = ["🍵", "الجمعة", "设计", "संशोधन", "👩🏽‍💻", "金曜日", "cafe\u{301}"][step % 7]
        switch step % 10 {
        case 0:
            let suffix = line + word + " \(step)"
            if step.isMultiple(of: 80) {
                return ("Send the draft (a.m. 09:00) · -$12.34 · https://a.invalid/one" + suffix,
                        "Share the draft (p.m. 01:00) · +$56.78 · https://b.invalid/two" + suffix)
            }
            if step % 80 == 10 {
                let before = ["Send", "上午9点30分", "20°C", "US$ 12.45"]
                let after = ["Share", "下午2点45分", "68°F", "CA$ 23.56"]
                return (before.joined(separator: line) + suffix, after.joined(separator: line) + suffix)
            }
            if step % 240 == 20 {
                return ("Send · 42 requests/min · ￥16/人 · 4 in by 4 in" + suffix,
                        "Share · 2 requests/s · ￥48/桌 · 6 ft by 4 ft" + suffix)
            }
            if step % 240 == 60 {
                return ("Send\t9:30 AM\t4 × 6 cm\t$9/word" + suffix,
                        "Share\t9:30 PM\t6 × 8 cm\t$18/page" + suffix)
            }
            if step % 80 == 30 {
                return ("Send · 12 km/h · 美元\t12.50 · 2026 年 12 月 24 日" + suffix,
                        "Share · 3.3 m/s · 欧元\t23.45 · 2027 年 11 月 23 日" + suffix)
            }
            if step % 80 == 50 {
                return ("Send · 20\t°C · 3 千米 · https://a.invalid/手册（旧）/1" + suffix,
                        "Share · 68\t°F · 4 千码 · https://b.invalid/说明（新）/2" + suffix)
            }
            if step % 160 == 70 {
                return ("Send · PO-36-AC · £85 per hour · 09:45 UTC+03:00" + suffix,
                        "Share · SO-47-MK · $650 per day · 12:30 UTC-04:30" + suffix)
            }
            if step % 240 == 100 {
                return ("Send · Mon, 1st June 2026 · £1 050 325.75 · v1.3.0" + suffix,
                        "Share · Fri, 4th June 2027 · £2 050 333.75 · v2.0.1" + suffix)
            }
            if step % 240 == 140 {
                return ("Send · 9:30 AM (CST) · +$25/month · 1\u{202f}000 mg" + suffix,
                        "Share · 9:30 PM (HKT) · -€25/year · 1\u{202f}000 kg" + suffix)
            }
            if step % 240 == 180 {
                return ("Send · 2.5 公斤荔枝 · 3吨 · 8千克" + suffix,
                        "Share · 2.5 磅荔枝 · 3噸 · 8克" + suffix)
            }
            if (step / 10).isMultiple(of: 2) {
                let period = (step / 10).isMultiple(of: 4) ? ("上午 09:00", "下午 01:00") : ("a.m. 9:00", "p.m. 1:00")
                return ("Send the draft · \(period.0) · €10.25 · https://a.invalid/one" + suffix,
                        "Share the draft · \(period.1) · €12.50 · https://b.invalid/two" + suffix)
            }
            return ("Send the draft at 15:00 for €10.25 via https://a.invalid/one." + suffix,
                    "Share the draft at 16:00 for €12.50 via https://b.invalid/two." + suffix)
        case 1:
            if step % 80 == 21 {
                // The third choice has no digits but completes the same move.
                let numbered = step % 160 == 21
                let slots = numbered ? ["09:00 ", "10:00 ", "11:00 "] : ["1、", "2、", "3、"]
                let names = numbered ? ["Room 1", "Sound", "Seating"] : ["仓库３", "音响", "座椅"]
                func list(_ order: [Int]) -> String {
                    slots.indices.map { slots[$0] + names[order[$0]] }.joined(separator: line)
                }
                return (list([0, 1, 2]), list([2, 0, 1]))
            }
            if step % 80 == 41 {
                let gap = breaks[(step / 160 + 6) % breaks.count]
                let (left, right) = step % 160 == 41 ? ("SKU-1001", "仓位1001") : ("仓位1001", "SKU-1001")
                let head = String(repeating: left + gap, count: 96)
                let tail = String(repeating: gap + right, count: 80)
                return (head + "07:35" + tail, head + "06:00" + tail)
            }
            if step % 80 == 61 {
                let gap = breaks[(step / 80 + 5) % breaks.count]
                return ("12 kg" + gap + "19", "12" + gap + "19 公升")
            }
            let value = String(repeating: word + line, count: 1 + step % 63)
            return (value, value)
        case 2:
            if step % 80 == 22 {
                // The clock and verb change together. Retain both original
                // times without undoing either wording change.
                let head = word + line
                return (head + "Send the draft at 15:00." + line + "明天 15:00 发稿。",
                        head + "Share the draft at 16:00." + line + "明天 16:00 交稿。")
            }
            return ("", word + line)
        case 3: return (word + line, "")
        case 4: return ("café" + line + word, "cafe\u{301}" + line + word + "\n")
        case 5:
            if step % 400 == 25 {
                // A shared title token separates the leading change. Without
                // period handling, grouping would split each clock in two.
                let count = DraftReview.groupLimit / 2
                return ("Send title" + line + String(repeating: "上午 09:00 end" + line, count: count),
                        "Edit title" + line + String(repeating: "下午 01:00 end" + line, count: count))
            }
            if step % 400 == 65 {
                return (String(repeating: "20°C" + line, count: 1_000),
                        String(repeating: "68°F" + line, count: 1_000))
            }
            let count = step % 100 == 5 ? 640 : 1 + step % 32
            return (String(repeating: "Old " + word + " text" + line, count: count),
                    String(repeating: "New " + word + " text" + line, count: count))
        case 6:
            if step % 100 == 66 {
                return ("https://a.invalid/x/4x6px.png, 4 × 6 cm",
                        "6 × 8 cm, https://a.invalid/x/4x6px.png")
            }
            if step % 100 == 46 {
                return ("At 9:30 AM UTC+02:00.", "At 9:30 PM UTC-05:00.")
            }
            if step % 100 == 26 {
                return ("Join at https://room.invalid/live and use PIN 5128.",
                        "Use PIN 5128 to join at https://room.invalid/live")
            }
            if step % 20 == 16 {
                let edge = step % 40 == 16
                    ? String(repeating: "请按原计划发送草稿", count: 60)
                    : String(repeating: word + line, count: 350)
                return (edge + "上午09:00" + edge, edge + "下午01:00" + edge)
            }
            if step % 100 == 86 {
                // A short move can sit in a much longer document. These
                // indents keep the common tail inside the comparison.
                let index = step / 100
                let (value, other) = [("09:40", "Utrecht"), ("€125", "€TBD"),
                                      ("https://a.invalid/join", "Paris")][index % 3]
                let indent = ["\u{a0}", "\u{202f}", "　", "\u{2003}"][(index / 3) % 4]
                let gap = " — 讨论五个门店的交接流程以及接下来两周的供货安排。请携带上次会谈的材料和确认单。 — "
                let rest = "。" + line + indent + String(repeating: "Record " + word + " 草稿" + line, count: 320)
                let a = value + gap + other + rest, b = other + gap + value + rest
                return index.isMultiple(of: 2) ? (a, b) : (b, a)
            }
            let length = step % 100 == 6 ? DraftReview.byteLimit - 1 : 1 + step % 512
            let prefix = String(repeating: "x", count: length)
            return (prefix + "!", prefix + "?")
        case 7:
            if step % 160 == 117 {
                let gap = breaks[(step / 160) % breaks.count]
                return ("08:20 领取车钥匙" + gap + "09:40 Call the studio" + gap + "11:15 打包纸箱",
                        "08:20 打包纸箱" + gap + "09:40 领取车钥匙" + gap + "11:15 Call the studio")
            }
            if step % 160 == 37 { return ("12\ttrue", "24\tfalse") }
            if step % 40 == 7 {
                // Three isolated substitutions separated by long unchanged spans.
                let echo = step % 80 == 47 ? " (Send a copy) " : " "
                let notes = echo + String(repeating: "Record " + word + " 草稿" + line, count: 180)
                return ("Send" + notes + "15:00" + notes + "today",
                        "Share" + notes + "16:30" + notes + "soon")
            }
            if step % 80 == 67 {
                return ("09:00 Review" + line + "13:00 Ship final proposal today",
                        "09:00 Ship final proposal today" + line + "13:00 Review")
            }
            if step % 40 == 27 {
                return ("1. Check delivery status" + line + "2. Ship today",
                        "1. Ship today" + line + "2. Check delivery status")
            }
            if step % 40 == 17 {
                let echo = String(repeating: "echo ", count: 180)
                return ("start " + echo, "start  echo " + echo)
            }
            return ("A\t" + word + " B", "A " + word + "\u{A0}B")
        case 8:
            if step % 80 == 8 {
                let body = line + String(repeating: "tolerance ", count: 620)
                return ("Ship" + body + "08:30 × 4 x 6 cm", "Send" + body + "14:15 × 4 x 6mm")
            }
            if step % 80 == 28 {
                // Both shared ends can be trimmed away. The changed
                // window then contains only two words and one clock.
                let intro = String(repeating: "same ", count: 125) + line
                let outro = line + String(repeating: "memo ", count: 125)
                let (x, y) = (step / 80).isMultiple(of: 2) ? ("Read", "Please Read") : ("Walk Walk", "Walk")
                func list(_ first: String, _ last: String) -> String {
                    intro + "07:15 " + first + line + "16:30 " + last + outro
                }
                return (list(x, y), list(y, x))
            }
            if step % 80 == 48 {
                // The long shared prefix can hide the first time slot.
                let lead = String(repeating: "Ready " + word + " ", count: 340) + line
                let times = ["01:15 ", "04:30 ", "07:15 ", "10:30 "]
                let names = ["Meet Alex：", "Meet Sam？", "Meet Kelly。", "Meet Jordan..."]
                func plan(_ shift: Int) -> String {
                    lead + times.indices.map { times[$0] + names[($0 + shift) % names.count] }.joined(separator: line)
                }
                return (plan(0), plan(3))
            }
            if step % 80 == 68 {
                // Repeated tasks and repeated units can both pull matches
                // across lines. Each change must stay in its own row.
                let gap = breaks[(step / 160 + 5) % breaks.count]
                let tail = gap + String(repeating: "x", count: 2_281)
                if step % 160 == 148 {
                    let old = ["09:15 读", "13:30 细读", "100 毫升", "12 公升"]
                    let new = ["09:15 细读", "13:30 读", "100 公升", "12 加仑"]
                    return (old.joined(separator: gap) + tail, new.joined(separator: gap) + tail)
                }
                return ("09:15 看" + gap + "13:30 看看" + gap + "11 kg" + tail,
                        "09:15 看看" + gap + "13:30 看" + gap + "13 g" + tail)
            }
            if step % 40 == 18 {
                let paragraph = "Please confirm delivery by Friday. 如需改期，请联系门店。" + line
                let body = " parcel. " + String(repeating: paragraph, count: 1_500) + " Report: "
                let units = (step / 40).isMultiple(of: 2)
                return ("May shipment" + body + (units ? "25 kg." : "red coat."),
                        "June delivery" + body + (units ? "25lb." : "blue bag."))
            }
            return ("　" + word + line + "旧稿", "新稿" + line + word)
        default:
            switch step % 80 {
            case 9: return ("Ship PO-123-A now", "Send SO-123-B later")
            case 29: return ("10% $10 plus $20", "10 % $20 and $30 ")
            case 49:
                let gap = [" ", "\u{a0}", "\u{202f}"][(step / 80) % 3]
                return ("Save 5" + gap + "% today", "Earn 5" + gap + "‰ tomorrow")
            case 69:
                let count = step % 160 == 69 ? 256 : 257
                return (String(repeating: "5%" + line, count: count),
                        String(repeating: "5 %" + line, count: count))
            default: return ("Last line" + line + word, "First line" + line + word + line + "End")
            }
        }
    }

    private static func check(_ step: Int) async throws -> Int {
        let (before, after) = drafts(step)
        guard let review = try await DraftReview.compare(before, after),
              review.edits.count <= DraftReview.groupLimit,
              review.edits.isEmpty == before.utf8.elementsEqual(after.utf8),
              review.preview().text.utf8.elementsEqual(after.utf8) else { throw Failure.comparison(step) }
        let ids = Set(review.edits.map(\.id))
        let original = review.preview(rejecting: ids)
        let keep = Set(ids.filter { ($0 + step / 10).isMultiple(of: 2) })
        let mixed = review.preview(rejecting: keep)
        guard original.text.utf8.elementsEqual(before.utf8), original.ranges.count == ids.count,
              mixed.ranges.count == ids.count, review.edits.count == ids.count else { throw Failure.range(step) }
        let units = Array(before.utf16)
        var expected = [UInt16]()
        var cursor = 0
        for (index, edit) in review.edits.enumerated() {
            let range = original.ranges[index]
            guard index == edit.id, range.location >= cursor, range.location <= units.count,
                  range.length == edit.original.utf16.count, range.length <= units.count - range.location,
                  units[range.location..<NSMaxRange(range)].elementsEqual(edit.original.utf16)
            else { throw Failure.range(step) }
            expected.append(contentsOf: units[cursor..<range.location])
            let slice = keep.contains(index) ? edit.original : edit.proposed
            guard mixed.ranges[index] == NSRange(location: expected.count, length: slice.utf16.count)
            else { throw Failure.range(step) }
            expected.append(contentsOf: slice.utf16)
            cursor = NSMaxRange(range)
        }
        expected.append(contentsOf: units[cursor...])
        guard expected.elementsEqual(mixed.text.utf16) else { throw Failure.range(step) }
        if step % 80 == 9 || step % 80 == 49 {
            let middle = before.split(separator: " ").dropFirst().dropLast().joined(separator: " ")
            let expected = step % 80 == 9 ? "Send PO-123-A later" : "Earn " + middle + " tomorrow"
            guard review.edits.map(\.details) == [[], .number, []],
                  review.preview(rejecting: [1]).text.utf8.elementsEqual(expected.utf8)
            else { throw Failure.details(step) }
        }
        if step % 80 == 22 {
            guard review.edits.map(\.details) == [[], .number, .number, []],
                  review.edits.map(\.line) == [2, 2, 3, 3],
                  review.preview(rejecting: [1, 2]).text.utf8.elementsEqual(
                      after.replacingOccurrences(of: "16:00", with: "15:00").utf8)
            else { throw Failure.details(step) }
        }
        if step % 80 == 29 {
            guard review.edits.map(\.details) == [[], .number, [], .number, []],
                  review.preview(rejecting: [1, 3]).text == "10 % $10 and $20 ",
                  review.preview(rejecting: [0, 2, 4]).text == "10% $20 plus $30"
            else { throw Failure.details(step) }
        }
        if step % 80 == 69 {
            guard review.grouped == (step % 160 != 69),
                  review.edits.allSatisfy({ $0.details.isEmpty }) else { throw Failure.details(step) }
        }
        if step % 400 == 25 {
            guard review.grouped, review.edits.count == 1 + DraftReview.groupLimit / 2,
                  review.edits.dropFirst().allSatisfy({
                      $0.original == "上午 09:00" && $0.proposed == "下午 01:00" && $0.details == .number
                  }) else { throw Failure.details(step) }
        }
        if step % 400 == 65 {
            let rows = mixed.text.split(whereSeparator: \.isNewline)
            guard review.grouped, rows.count == 1_000, rows.contains("20°C"), rows.contains("68°F"),
                  rows.allSatisfy({ $0 == "20°C" || $0 == "68°F" }) else { throw Failure.details(step) }
        }
        if step % 40 == 7 {
            guard review.edits.map(\.line) == [1, 181, 361],
                  review.edits.map(\.details) == [[], .number, []],
                  review.edits.map(\.original) == ["Send", "15:00", "today"],
                  review.edits.map(\.proposed) == ["Share", "16:30", "soon"]
            else { throw Failure.details(step) }
        }
        if step % 80 == 41 {
            guard review.edits.map(\.line) == [97], review.edits.map(\.details) == [.number],
                  review.edits.map(\.original) == ["07:35"], review.edits.map(\.proposed) == ["06:00"]
            else { throw Failure.details(step) }
        }
        if step % 80 == 61 {
            guard let separator = before.first(where: \.isNewline) else { throw Failure.details(step) }
            let gap = String(separator)
            guard review.edits.map(\.line) == [1, 2], review.edits.map(\.details) == [.number, .number],
                  review.preview(rejecting: [0]).text == "12 kg" + gap + "19 公升",
                  review.preview(rejecting: [1]).text == "12" + gap + "19"
            else { throw Failure.details(step) }
        }
        if step % 160 == 37 {
            guard review.edits.map(\.details) == [.number, []],
                  review.preview(rejecting: [0]).text == "12\tfalse" else { throw Failure.details(step) }
        }
        if step % 100 == 26 || step % 100 == 66 {
            guard review.edits.map(\.details) == [[.number, .link]] else { throw Failure.details(step) }
        }
        if step % 100 == 86 {
            let expectedMark: ReviewDetails = (step / 100) % 3 == 2 ? .link : .number
            guard review.edits.map(\.details) == [expectedMark],
                  review.preview(rejecting: [0]).text.utf8.elementsEqual(before.utf8)
            else { throw Failure.details(step) }
        }
        if step % 100 == 46 {
            guard review.edits.map(\.details) == [.number],
                  review.edits.map(\.original) == ["9:30 AM UTC+02:00"],
                  review.edits.map(\.proposed) == ["9:30 PM UTC-05:00"]
            else { throw Failure.details(step) }
        }
        if step % 160 == 117 {
            guard review.edits.map(\.line) == [1, 2, 3], review.edits.allSatisfy({ $0.details.isEmpty }),
                  review.edits.map(\.original) == ["领取车钥匙", "Call the studio", "打包纸箱"],
                  review.edits.map(\.proposed) == ["打包纸箱", "领取车钥匙", "Call the studio"]
            else { throw Failure.details(step) }
        }
        if step % 80 == 67 {
            guard review.edits.map(\.line) == [1, 2], review.edits.allSatisfy({ $0.details.isEmpty }),
                  review.edits.map(\.original) == ["Review", "Ship final proposal today"],
                  review.edits.map(\.proposed) == ["Ship final proposal today", "Review"]
            else { throw Failure.details(step) }
        } else if step % 40 == 27 {
            guard review.edits.map(\.line) == [1, 2], review.edits.allSatisfy({ $0.details.isEmpty }),
                  review.edits.map(\.original) == ["Check delivery status", "Ship today"],
                  review.edits.map(\.proposed) == ["Ship today", "Check delivery status"]
            else { throw Failure.details(step) }
        }
        if step % 80 == 21 {
            let flagged = Set(review.edits.filter { $0.details == .number }.map(\.id))
            guard flagged == [0, 1, 2], review.edits.map(\.line) == [1, 2, 3],
                  review.preview(rejecting: flagged).text.utf8.elementsEqual(before.utf8)
            else { throw Failure.details(step) }
        }
        if step % 160 == 117 || step % 40 == 27 || step % 80 == 21 {
            // Here each edit contains exactly one whole task. Check the warning
            // against occurrences in the actual result for every combination.
            let moves = review.taskMoves
            guard moves.map(\.originalID) == Array(review.edits.indices),
                  moves.map(\.proposedID) == (moves.count == 2 ? [1, 0] : [1, 2, 0])
            else { throw Failure.details(step) }
            for mask in 0..<(1 << moves.count) {
                let rejected = Set(ids.filter { mask & (1 << $0) != 0 })
                let text = review.preview(rejecting: rejected).text
                for move in moves {
                    let task = review.edits[move.originalID].original
                    let count = text.components(separatedBy: String(task)).count - 1
                    let issue = move.conflict(rejecting: rejected)
                    guard (count == 1 && issue == nil) || (count == 0 && issue == .missing)
                            || (count == 2 && issue == .duplicate) else { throw Failure.details(step) }
                }
            }
        }
        if step % 80 == 8 {
            guard review.edits.map(\.details) == [[], .number, .number],
                  review.edits.map(\.original) == ["Ship", "08:30", "4 x 6 cm"],
                  review.edits.map(\.proposed) == ["Send", "14:15", "4 x 6mm"],
                  review.preview(rejecting: [2]).text.hasSuffix("14:15 × 4 x 6 cm")
            else { throw Failure.details(step) }
        }
        if step % 80 == 28 {
            let moves = review.taskMoves
            guard review.edits.map(\.line) == [2, 3], moves.map(\.originalID) == [0, 1],
                  moves.map(\.proposedID) == [1, 0],
                  moves.compactMap({ $0.conflict(rejecting: [0]) }) == [.duplicate, .missing],
                  moves.compactMap({ $0.conflict(rejecting: [1]) }) == [.missing, .duplicate]
            else { throw Failure.details(step) }
        }
        if step % 80 == 48 {
            let moves = review.taskMoves
            let old = Array(before.split(whereSeparator: \.isNewline).dropFirst())
            let new = Array(after.split(whereSeparator: \.isNewline).dropFirst())
            guard review.edits.map(\.line) == [2, 3, 4, 5], moves.map(\.originalID) == [0, 1, 2, 3],
                  moves.map(\.proposedID) == [1, 2, 3, 0], old.count == 4, new.count == 4
            else { throw Failure.details(step) }
            for mask in 0..<16 {
                let rejected = Set(ids.filter { mask & (1 << $0) != 0 })
                let lines = Array(review.preview(rejecting: rejected).text.split(whereSeparator: \.isNewline).dropFirst())
                guard lines.count == 4 else { throw Failure.details(step) }
                for i in 0..<4 {
                    let target = rejected.contains(i) ? old[i] : new[i]
                    let count = lines.filter { $0.dropFirst(6) == old[i].dropFirst(6) }.count
                    let issue = moves[i].conflict(rejecting: rejected)
                    guard lines[i].utf8.elementsEqual(target.utf8),
                          issue == (count == 0 ? .missing : count == 2 ? .duplicate : nil)
                    else { throw Failure.details(step) }
                }
            }
        }
        if step % 80 == 68 {
            let moves = review.taskMoves
            let flags: [ReviewDetails] = step % 160 == 148 ? [[], [], .number, .number] : [[], [], .number]
            guard review.edits.map(\.line) == Array(1...flags.count), review.edits.map(\.details) == flags,
                  moves.map(\.originalID) == [0, 1], moves.map(\.proposedID) == [1, 0],
                  let separator = before.first(where: \.isNewline)
            else { throw Failure.details(step) }
            let old = before.split(separator: separator), new = after.split(separator: separator)
            guard old.count == flags.count + 1, new.count == old.count else { throw Failure.details(step) }
            for mask in 0..<(1 << flags.count) {
                let rejected = Set(ids.filter { mask & (1 << $0) != 0 })
                let chosen = old.indices.map { rejected.contains($0) ? old[$0] : new[$0] }
                let text = review.preview(rejecting: rejected).text
                guard text.utf8.elementsEqual(chosen.joined(separator: String(separator)).utf8),
                      moves.compactMap({ $0.conflict(rejecting: rejected) }).count
                          == (rejected.contains(0) == rejected.contains(1) ? 0 : 2)
                else { throw Failure.details(step) }
            }
        }
        if step % 40 == 18 {
            let units = (step / 40).isMultiple(of: 2)
            guard review.edits.map(\.details) == [[], units ? .number : []],
                  review.edits.map(\.line) == [1, 1_501],
                  review.preview(rejecting: [0]).text.utf8.elementsEqual(
                    ("May shipment" + after.dropFirst("June delivery".count)).utf8)
            else { throw Failure.details(step) }
        }
        if step % 20 == 16 {
            let changes = review.edits
            guard changes.count == 1, changes[0].details == .number, changes[0].original == "上午09:00",
                  changes[0].proposed == "下午01:00", changes[0].line == (step % 40 == 16 ? 1 : 351)
            else { throw Failure.details(step) }
        }
        if step % 40 == 17 {
            guard review.edits.map(\.proposed) == ["  ", "echo "],
                  review.preview().ranges.last == NSRange(location: after.utf16.count - 5, length: 5)
            else { throw Failure.range(step) }
        }
        if step.isMultiple(of: 10) {
            let flagged = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
            let accepted = review.preview(rejecting: flagged)
            guard flagged.count == 3,
                  accepted.text.utf8.elementsEqual(("Share" + before.dropFirst(4)).utf8)
            else { throw Failure.details(step) }
            let pending = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                return try await DraftReview.compare(before, after)
            }
            do { _ = try await pending.value; throw Failure.cancellation(step) }
            catch is CancellationError {}
        }
        return ids.count
    }

    private static func report(_ label: String, since start: ContinuousClock.Instant, pairs: Int, edits: Int) {
        var usage = rusage()
        #if canImport(Darwin)
        getrusage(RUSAGE_SELF, &usage)
        let peak = usage.ru_maxrss / 1024
        #elseif canImport(Glibc)
        getrusage(Int32(RUSAGE_SELF.rawValue), &usage)
        let peak = usage.ru_maxrss
        #else
        let peak = 0
        #endif
        let elapsed = start.duration(to: .now).components.seconds
        let line = "\(label) elapsed_s=\(elapsed) pairs=\(pairs) edits=\(edits) cancelled=\((pairs + 9) / 10) peak_KiB=\(peak)\n"
        FileHandle.standardOutput.write(Data(line.utf8))
    }

    static func main() async throws {
        let start = ContinuousClock.now
        let arguments = CommandLine.arguments.dropFirst()
        if arguments == ["--check"] {
            // Exercise all eight line breaks, seven scripts and ten edit patterns.
            var edits = 0
            for step in 0..<210 { edits += try await check(step) }
            report("PASS", since: start, pairs: 210, edits: edits)
            return
        }
        guard arguments.count == 1, let value = arguments.first, let seconds = Int(value),
              (1...86_400).contains(seconds) else {
            let help = arguments == ["--help"] || arguments == ["-h"]
            let stream = help ? FileHandle.standardOutput : FileHandle.standardError
            stream.write(Data("Usage: exercise-review --check | SECONDS (1...86400)\n".utf8))
            exit(help ? 0 : 64)
        }
        let stop = start + .seconds(seconds)
        var next = start
        var pairs = 0, edits = 0
        while ContinuousClock.now < stop {
            edits += try await check(pairs)
            pairs += 1
            let now = ContinuousClock.now
            if now >= next {
                report("RUN", since: start, pairs: pairs, edits: edits)
                next = now + .seconds(300)
            }
            try await Task.sleep(until: min(stop, now + .milliseconds(200)), clock: .continuous)
        }
        report("PASS", since: start, pairs: pairs, edits: edits)
    }
}
