import Foundation
import OneclickReview
import Testing

@Test func fixedTaskMovesReportOnlyActualConflictsInEachPreview() async throws {
    for gap in ["\n", "\r\n", "\u{2028}"] {
        for labels in [["1. ", "3. ", "5. "], ["08:15 ", "10:30 ", "14:00 "]] {
            let tasks = ["Meet Alex", "Meet Jordan", "Meet Lee"]
            func draft(_ names: [String]) -> String {
                (["🧾 Cafe\u{301}"] + names.indices.map { labels[$0] + names[$0] }).joined(separator: gap)
            }
            let result = try await DraftReview.compare(draft(tasks), draft([tasks[2], tasks[0], tasks[1]]))
            let review = try #require(result)
            let moves = review.taskMoves
            try #require(moves.map { [$0.originalID, $0.proposedID] } == [[0, 1], [1, 2], [2, 0]])
            for mask in 0..<8 {
                var keep = Set(tasks.indices.filter { mask & (1 << $0) != 0 })
                keep.formUnion([-1, 99])
                let preview = review.preview(rejecting: keep)
                let rows = preview.text.components(separatedBy: gap).dropFirst()
                for move in moves {
                    let task = tasks[move.originalID]
                    let count = rows.filter { $0.hasSuffix(task) }.count
                    let expected: DraftReview.TaskMove.Conflict? = count == 0 ? .missing : count == 2 ? .duplicate : nil
                    #expect(move.conflict(rejecting: keep) == expected)
                }
            }
        }
    }
}

@Test func keepingNumberedTasksKeepsEveryMemberOfTheirCycle() async throws {
    let tasks = ["Room 1", "Sound", "Seating"]
    let proposal = [tasks[2], tasks[0], tasks[1]]
    func page(_ rows: [String]) -> String {
        "09:00 \(rows[0])\n10:00 \(rows[1])\n11:00 \(rows[2])"
    }
    let result = try await DraftReview.compare(page(tasks), page(proposal))
    let review = try #require(result)
    try #require(review.edits.map(\.line) == [1, 2, 3])
    #expect(review.edits.map(\.details) == [.number, .number, .number])
    #expect(review.edits.map(\.original) == ["Room 1", "Sound", "Seating"])
    let flagged = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
    #expect(review.preview(rejecting: flagged).text == page(tasks))
    #expect(review.preview().text == page(proposal))
    #expect(review.taskMoves.map(\.proposedID) == [1, 2, 0])
    #expect(review.taskMoves.compactMap { $0.conflict(rejecting: flagged) }.isEmpty)
    #expect(review.taskMoves.compactMap { $0.conflict(rejecting: [0]) } == [.duplicate, .missing])
}

@Test func interleavedPlainTasksStillMoveWhenKeepingNumberedOnes() async throws {
    let tasks = ["设备３", "Lights", "Sound", "Seating", "Music", "Desk 1"]
    let proposal = [3, 4, 0, 2, 1, 5].map { tasks[$0] }
    for labels in [["1、", "2、", "3、", "4、", "5、", "6、"],
                   ["07:10 ", "08:20 ", "09:30 ", "10:40 ", "11:50 ", "12:00 "]] {
        func page(_ rows: [String]) -> String {
            rows.indices.map { labels[$0] + rows[$0] }.joined(separator: "\r\n")
        }
        let result = try await DraftReview.compare(page(tasks), page(proposal))
        let review = try #require(result)
        try #require(review.edits.map(\.line) == [1, 2, 3, 4, 5])
        #expect(review.edits.map(\.details) == [.number, [], .number, .number, []])
        let moves = review.taskMoves
        try #require(moves.map(\.proposedID) == [2, 4, 3, 0, 1])
        let flagged = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
        #expect(review.preview(rejecting: flagged).text == page(["设备３", "Music", "Sound", "Seating", "Lights", "Desk 1"]))
        #expect(moves.compactMap { $0.conflict(rejecting: flagged) }.isEmpty)
        for mask in 0..<32 {
            let keep = Set(review.edits.indices.filter { mask & (1 << $0) != 0 })
            let words = tasks.indices.map { keep.contains($0) ? tasks[$0] : proposal[$0] }
            let preview = review.preview(rejecting: keep)
            #expect(preview.text.utf8.elementsEqual(page(words).utf8))
            for move in moves {
                let i = move.originalID
                let text = (preview.text as NSString).substring(with: preview.ranges[i])
                #expect(text.utf8.elementsEqual(words[i].utf8))
                let count = words.filter { $0 == tasks[i] }.count
                let expected: DraftReview.TaskMove.Conflict? = count == 0 ? .missing : count == 2 ? .duplicate : nil
                #expect(move.conflict(rejecting: keep) == expected)
            }
        }
    }
}

@Test func equalDigitsInDifferentTasksNeverStandInForWholeNames() async throws {
    for (x, y) in [("Room 1", "Gate 1"), ("B2 gate", "B2 door"), ("PO-12-A", "PO-12-B"),
                   ("Station 4!", "Gate 4?")] {
        let old = "Notes\n09:00 \(x)\n10:00 \(y)"
        let new = "Notes\n09:00 \(y)\n10:00 \(x)"
        let result = try await DraftReview.compare(old, new)
        let review = try #require(result)
        #expect(review.edits.map(\.details) == [.number, .number])
        #expect(review.taskMoves.map(\.proposedID) == [1, 0])
        #expect(review.preview(rejecting: [0]).text == "Notes\n09:00 \(x)\n10:00 \(x)")
    }
}

@Test func aClippedNumberedCycleStaysSeparateFromTheTitleAndFooter() async throws {
    let pad = String(repeating: "📋", count: 601)
    for gap in ["\u{85}", "\u{2028}", "\r\n"] {
        let old = [pad, "07:00", "09:00 Room 1", "10:00 Sound", "11:00 Seating", "Before", pad]
        let new = [pad, "09:00", "09:00 Seating", "10:00 Room 1", "11:00 Sound", "After", pad]
        let result = try await DraftReview.compare(old.joined(separator: gap), new.joined(separator: gap))
        let review = try #require(result)
        try #require(review.edits.map(\.line) == [2, 3, 4, 5, 6])
        #expect(review.edits.map(\.details) == [.number, .number, .number, .number, []])
        #expect(review.taskMoves.map { [$0.originalID, $0.proposedID] } == [[1, 2], [2, 3], [3, 1]])
        var kept = old
        kept[5] = "After"
        #expect(review.preview(rejecting: [0, 1, 2, 3]).text.utf8.elementsEqual(kept.joined(separator: gap).utf8))
    }
}

@Test func numberedMovesStillRequireUnambiguousNamesAndUnchangedLabels() async throws {
    let old = "09:00 Room 1\n10:00 Sound\n11:00 Seating"
    let new = "09:00 Seating\n10:00 Room 1\n11:00 Sound"
    let ambiguous = ["15", "Pay €17.50", "12 kg", "09:30", "UTC 3", "Meet 7pm", "到3点见", "费用100元整",
                     "Open https://room.invalid/1", "Sound"]
    var cases = ambiguous.map { (old.replacingOccurrences(of: "Room 1", with: $0),
                                 new.replacingOccurrences(of: "Room 1", with: $0)) }
    cases += [(old, new.replacingOccurrences(of: "10:00", with: "10:30")),
              (old, new.replacingOccurrences(of: "Room 1", with: "Room 2")),
              (old, new + "\n12:00 Lunch"), (old, "09:00 Seating\n10:00 Room 1"),
              ("09:00 Café 1\n10:00 Read", "09:00 Read\n10:00 Cafe\u{301} 1")]
    for (a, b) in cases {
        let result = try await DraftReview.compare(a, b)
        let review = try #require(result)
        #expect(review.taskMoves.isEmpty, "\(a) → \(b)")
    }
}

@Test func numberedTaskChoicesStayInsideTheReviewBudget() async throws {
    for count in [DraftReview.groupLimit, DraftReview.groupLimit + 1] {
        func rows(_ step: Int) -> String {
            (0..<count).map { "\($0 + 1). Gate \(($0 + step) % count)" }.joined(separator: "\n")
        }
        let before = rows(0), after = rows(1)
        let result = try await DraftReview.compare(before, after)
        let review = try #require(result)
        #expect(review.edits.count <= DraftReview.groupLimit)
        #expect(review.taskMoves.count == (count == DraftReview.groupLimit ? count : 0))
        #expect(review.preview().text == after)
        let flagged = Set(review.edits.filter { !$0.details.isEmpty }.map(\.id))
        #expect(review.preview(rejecting: flagged).text == before)
    }
}

@Test func clippedTaskPrefixesKeepTheTimeAndPunctuationWithEachChoice() async throws {
    let heads = ["\t01:15\t", "\t04:30\t", "\t07:15\t", "\t10:30\t"]
    let old = ["Meet Alex：", "Meet Sam？", "Meet Kelly。", "Meet Jordan..."]
    let new = [old[3], old[0], old[1], old[2]]
    for gap in ["\u{c}", "\r\n", "\u{2028}"] {
        let prefix = String(repeating: "ready ", count: 721) + gap
        func draft(_ words: [String]) -> String {
            prefix + words.indices.map { heads[$0] + words[$0] }.joined(separator: gap)
        }
        let value = try await DraftReview.compare(draft(old), draft(new))
        let review = try #require(value)
        try #require(review.edits.map(\.line) == [2, 3, 4, 5])
        #expect(review.edits.allSatisfy { $0.details.isEmpty })
        #expect(review.taskMoves.map(\.proposedID) == [1, 2, 3, 0])
        #expect(review.taskMoves.compactMap { $0.conflict(rejecting: [0]) } == [.duplicate, .missing])
        for mask in 0..<16 {
            let keep = Set(old.indices.filter { mask & (1 << $0) != 0 })
            let words = old.indices.map { keep.contains($0) ? old[$0] : new[$0] }
            #expect(review.preview(rejecting: keep).text.utf8.elementsEqual(draft(words).utf8))
        }
    }
}

@Test func clippedTitleAndFooterLeaveTheTwoTaskListsIndependent() async throws {
    let old = ["Today", "１、送货 🧾", "３、核对包装", "Next", "08:00 Call Alex now!", "12:00 Call Grace now?", "Entry"]
    let new = ["Tomorrow", "１、核对包装", "３、送货 🧾", "Next", "08:00 Call Grace now?", "12:00 Call Alex now!", "Exit"]
    for gap in ["\r\n", "\u{85}", "\u{2028}"] {
        func draft(_ lines: [String]) -> String {
            String(repeating: "ready ", count: 721) + gap + lines.joined(separator: gap)
                + gap + String(repeating: "shared ", count: 108)
        }
        let value = try await DraftReview.compare(draft(old), draft(new))
        let review = try #require(value)
        let lines = review.edits.map(\.line)
        try #require(lines == [2, 3, 4, 6, 7, 8])
        #expect(review.taskMoves.map { [$0.originalID, $0.proposedID] } == [[1, 2], [2, 1], [3, 4], [4, 3]])
        for mask in 0..<64 {
            let keep = Set(lines.indices.filter { mask & (1 << $0) != 0 })
            var mixed = new
            for i in keep { mixed[lines[i] - 2] = old[lines[i] - 2] }
            #expect(review.preview(rejecting: keep).text.utf8.elementsEqual(draft(mixed).utf8))
        }
    }
}

@Test func clippedTaskRunsStillRejectHiddenDuplicatesAndMarkedTasks() async throws {
    let prefix = String(repeating: "Notes ", count: 440) + "\n"
    for filler in ["06:00 Call Alex now!\n", "06:00 Pay €17.50\n", "06:00 Visit https://room.invalid/\n"] {
        let a = prefix + filler + "08:00 Call Alex now!\n13:00 Call Grace now?"
        let b = prefix + filler + "08:00 Call Grace now?\n13:00 Call Alex now!"
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        #expect(review.taskMoves.isEmpty)
    }
}

@Test func clippedClockAndTwoWordsKeepBothTaskChoices() async throws {
    for gap in ["\n", "\r\n", "\u{85}", "\u{2028}"] {
        let prefix = String(repeating: "same ", count: 125) + gap
        let suffix = gap + String(repeating: "memo ", count: 125)
        func draft(_ first: String, _ last: String) -> String {
            prefix + "07:15 " + first + gap + "16:30 " + last + suffix
        }
        for (x, y) in [("Read", "Please Read"), ("Walk Walk", "Walk")] {
            let value = try await DraftReview.compare(draft(x, y), draft(y, x))
            let review = try #require(value)
            try #require(review.edits.map(\.line) == [2, 3])
            #expect(review.edits.allSatisfy { $0.details.isEmpty })
            #expect(review.taskMoves.map(\.proposedID) == [1, 0])
            #expect(review.taskMoves.compactMap { $0.conflict(rejecting: [0]) } == [.duplicate, .missing])
            #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(draft(x, x).utf8))
            #expect(review.preview(rejecting: [1]).text.utf8.elementsEqual(draft(y, y).utf8))
        }
    }
}

@Test func clippedClockStillRequiresCompleteUnambiguousTasks() async throws {
    let prefix = String(repeating: "same ", count: 125) + "\n"
    let suffix = "\n" + String(repeating: "memo ", count: 125)
    for first in ["16:30 ", "26:00 ", "10:00 Read\n11:00 ", "06:00 Pay €15\n07:15 "] {
        let a = prefix + first + "Read\n16:30 Please Read" + suffix
        let b = prefix + first + "Please Read\n16:30 Read" + suffix
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        #expect(review.taskMoves.isEmpty)
    }
}

@Test func clippedClockTasksKeepTheirSharedWordAndTime() async throws {
    let pad = String(repeating: "x", count: 2_281)
    for gap in ["\n", "\r\n", "\u{85}", "\u{2028}", "\u{2029}"] {
        for (head, tail) in [("", gap + pad), (pad + gap, ""), (pad + gap, gap + pad)] {
            for indent in ["", "  "] {
                func draft(_ a: String, _ b: String) -> String {
                    head + indent + "09:15 " + a + gap + indent + "13:30 " + b + tail
                }
                let result = try await DraftReview.compare(draft("读", "细读"), draft("细读", "读"))
                let review = try #require(result)
                try #require(review.edits.map(\.original) == ["", "细"])
                #expect(review.edits.map(\.proposed) == ["细", ""])
                #expect(review.edits.allSatisfy { $0.details.isEmpty })
                #expect(review.taskMoves.map(\.proposedID) == [1, 0])
                #expect(review.preview(rejecting: [0]).text == draft("读", "读"))
                #expect(review.preview(rejecting: [1]).text == draft("细读", "细读"))
            }
        }
    }
}

@Test func clippedReadingsNeedAnExactScheduleBeforeReportingMoves() async throws {
    let suffix = "\u{2028}" + String(repeating: "x", count: 2_281)
    for (first, second, a, b) in [
        ("09:15", "13:99", "读", "细读"), ("09:15", "09:15", "读", "细读"),
        ("09:15", "12", "读", "细读"), ("10", "12", "毫升", "升")
    ] {
        func draft(_ x: String, _ y: String) -> String {
            first + " " + x + "\u{2028}" + second + " " + y + suffix
        }
        let result = try await DraftReview.compare(draft(a, b), draft(b, a))
        let review = try #require(result)
        try #require(review.edits.map(\.line) == [1, 2])
        #expect(review.taskMoves.isEmpty)
        #expect(review.preview(rejecting: [0]).text == draft(a, a))
        #expect(review.preview(rejecting: [1]).text == draft(b, b))
    }
}

@Test func shortClockRotationsKeepAdjacentReadingsIndependent() async throws {
    let original = ["09:15 读", "13:30 细读"]
    let proposal = ["09:15 细读", "13:30 读"]
    let bare = try await DraftReview.compare(original.joined(separator: "\n"), proposal.joined(separator: "\n"))
    let rotation = try #require(bare)
    #expect(rotation.taskMoves.map(\.proposedID) == [1, 0])
    #expect(rotation.edits.allSatisfy { $0.details.isEmpty })

    let old = original + ["100 毫升", "12 升"]
    let new = proposal + ["150 公升", "13 加仑"]
    let value = try await DraftReview.compare(old.joined(separator: "\n"), new.joined(separator: "\n"))
    let review = try #require(value)
    try #require(review.edits.map(\.line) == [1, 2, 3, 4])
    for mask in 0..<16 {
        let keep = Set(old.indices.filter { mask & (1 << $0) != 0 })
        let lines = old.indices.map { keep.contains($0) ? old[$0] : new[$0] }
        #expect(review.preview(rejecting: keep).text == lines.joined(separator: "\n"))
    }
}

@Test func mixedNotesNeverTradeAnUnchangedTimeForAnotherLine() async throws {
    let pad = String(repeating: "x", count: 2_281)
    for gap in ["\n", "\r\n", "\u{85}", "\u{2028}", "\u{2029}"] {
        for (first, last) in [("看", "看看"), ("读", "细读"), ("Go now!", "Go Go")] {
            let old = ["09:15 " + first, "13:30 " + last, "11 kg"]
            let new = ["09:15 " + last, "13:30 " + first, "13 g"]
            for (head, tail) in [("", ""), ("", gap + pad), (pad + gap, ""), ("备注" + gap, gap + pad)] {
                func draft(_ rows: [String]) -> String { head + rows.joined(separator: gap) + tail }
                let result = try await DraftReview.compare(draft(old), draft(new))
                let review = try #require(result)
                try #require(review.edits.map(\.details) == [[], [], .number])
                #expect(review.taskMoves.map(\.proposedID) == [1, 0])
                for mask in 0..<8 {
                    let keep = Set(old.indices.filter { mask & (1 << $0) != 0 })
                    let expected = draft(old.indices.map { keep.contains($0) ? old[$0] : new[$0] })
                    #expect(review.preview(rejecting: keep).text.utf8.elementsEqual(expected.utf8))
                }
            }
        }
    }
}

@Test func changingATitlePriceDoesNotPullInTheNextTimeSlot() async throws {
    let head = String(repeating: "📦", count: 600) + "\u{85}"
    let old = ["Charge €25.00", "09:15 Go now!", "13:30 Go Go"]
    let new = ["Charge €26.00", "09:15 Go Go", "13:30 Go now!"]
    func draft(_ rows: [String]) -> String { head + rows.joined(separator: "\u{85}") }
    let result = try await DraftReview.compare(draft(old), draft(new))
    let review = try #require(result)
    try #require(review.edits.map(\.details) == [.number, [], []])
    #expect(review.taskMoves.map { [$0.originalID, $0.proposedID] } == [[1, 2], [2, 1]])
    #expect(review.preview(rejecting: [0, 1]).text == draft([old[0], old[1], new[2]]))
}

@Test func clocksInsideTaskNamesDoNotBecomePlainMoves() async throws {
    for gap in ["\n", "\u{85}"] {
        let tail = gap + "11 kg" + gap + String(repeating: "x", count: 2_281)
        let a = "09:15 到上午九点" + gap + "13:30 到下午五点" + tail
        let b = "09:15 到下午五点" + gap + "13:30 到上午九点" + tail
        let result = try await DraftReview.compare(a, b)
        let review = try #require(result)
        #expect(review.taskMoves.isEmpty)
        #expect(review.edits.allSatisfy { $0.details == .number })
    }
}

@Test func movesUseCompleteTasksAndStayInsideEachList() async throws {
    let x = "1. Call Alex\n2. Call Lee", y = "1. Call Lee\n2. Call Alex"
    let value = try await DraftReview.compare("Today\n\(x)\n\n\(y)", "Tomorrow\n\(y)\n\n\(x)")
    let review = try #require(value)
    let moves = review.taskMoves
    #expect(moves.map { [$0.originalID, $0.proposedID] } == [[1, 2], [2, 1], [3, 4], [4, 3]])
    #expect(moves.compactMap { $0.conflict(rejecting: [0, 1, 3, 4]) } == [.duplicate, .missing])
    let cancelled = await Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return review.taskMoves
    }.value
    #expect(cancelled.isEmpty)
    #expect(review.taskMoves == moves)
}

@Test func taskMoveHintsHaveBoundedInputsAndNoEffectOnChoices() async throws {
    let a = "1. Read\n2. Walk", b = "1. Walk\n2. Read"
    for prefix in ["", String(repeating: "\n", count: 511), String(repeating: "📋", count: 4_096) + "\n"] {
        let value = try await DraftReview.compare(prefix + a, prefix + b)
        let review = try #require(value)
        let moves = review.taskMoves
        #expect(moves.count == (prefix.isEmpty ? 2 : 0))
        #expect(review.preview(rejecting: [0]).text == prefix + "1. Read\n2. Read")
    }
}

@Test func taskMoveLineLimitsIncludeTrailingEmptyRowsAndExactUnicodeBreaks() async throws {
    let title = "🧾 Café\u{a0}—\u{200d}€ 👩🏽‍💻 e\u{301}"
    for gap in ["\n", "\r", "\r\n", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}"] {
        for count in [509, 510] {
            let lead = title + String(repeating: gap, count: count)
            let a = lead + "1. Read" + gap + "2. Walk" + gap
            let b = lead + "1. Walk" + gap + "2. Read" + gap
            let value = try await DraftReview.compare(a, b)
            let review = try #require(value)
            #expect(review.edits.map(\.line) == [count + 1, count + 2])
            #expect(review.taskMoves.count == (count == 509 ? 2 : 0))
        }
    }
}

@Test func ambiguousOrEditedTaskListsDoNotProduceMoveWarnings() async throws {
    for (a, b) in [
        ("1. Buy tea\n2. Buy rice\n3. Buy tea", "1. Buy rice\n2. Buy tea\n3. Buy tea"),
        ("1. Café\n2. Cafe\u{301}\n3. Walk", "1. Walk\n2. Cafe\u{301}\n3. Café"),
        ("1. Call Alex\n2. Meet Lee", "1. Call Lee\n2. Meet Alex"),
        ("1. Buy\n2. Sell", "1. Sell\n3. Buy"),
        ("09:00 AM Meet\n11:00 PM Send", "09:00 PM Send\n11:00 AM Meet"),
        ("Take notes\nGo home", "Go home\nTake notes"),
        ("1. Walk\n2. Call", "1. Call\n2. Walk\n3. Read")
    ] {
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        #expect(review.taskMoves.isEmpty, "\(a) → \(b)")
    }
}

@Test func aStandaloneClockMatchingTheFirstLabelCannotMoveTheSchedule() async throws {
    let a = "Équipe\n07:00\n09:00 Call the studio\n13:00 Send mail\n19 kg"
    let b = "Équipe de jour\n09:00\n09:00 Send mail\n13:00 Call the studio\n17lb"
    for (old, new) in [(a, b), (b, a)] {
        let result = try await DraftReview.compare(old, new)
        let review = try #require(result)
        try #require(review.edits.map(\.line) == [1, 3, 4, 5])
        #expect(review.taskMoves.count == 2)
        for mask in 0..<16 {
            let keep = Set(review.edits.indices.filter { mask & (1 << $0) != 0 })
            let lines = review.preview(rejecting: keep).text.components(separatedBy: "\n")
            try #require(lines.count == 5)
            #expect(lines[2].hasPrefix("09:00 "))
            #expect(lines[3].hasPrefix("13:00 "))
        }
    }
}

@Test func aMultilineHeadingOutsideTheScheduleDoesNotHideConflicts() async throws {
    for gap in ["\n", "\r\n", "\u{2028}", "\u{85}"] {
        let x = ["Équipe", "07:00", "1. Buy tea", "2. Walk home", "19 kg"]
        let y = ["Équipe de jour", "09:00", "1. Walk home", "2. Buy tea", "17lb"]
        let value = try await DraftReview.compare(x.joined(separator: gap), y.joined(separator: gap))
        let review = try #require(value)
        let moves = review.taskMoves
        let lines = moves.map { [review.edits[$0.originalID].line, review.edits[$0.proposedID].line] }
        #expect(lines == [[3, 4], [4, 3]])
        if let first = moves.first {
            #expect(moves.compactMap { $0.conflict(rejecting: [first.originalID]) } == [.duplicate, .missing])
        }
    }
    let a = "Équipe\n07:00\n1. Buy tea\n2. Walk home"
    let b = "Équipe de jour\r\n09:00\n1. Walk home\n2. Buy tea"
    let value = try await DraftReview.compare(a, b)
    let review = try #require(value)
    #expect(review.taskMoves.isEmpty)
}

@Test func taskMovesShareTheRepairedSlotsAndStayWithinTheEditBudget() async throws {
    let a = "Today\n09:00 Call the studio\n13:00 Send mail\nEnd."
    let b = "Tomorrow\n09:00 Send mail\n13:00 Call the studio\nDone."
    let value = try await DraftReview.compare(a, b)
    let review = try #require(value)
    let moves = review.taskMoves
    #expect(moves.map { [$0.originalID, $0.proposedID] } == [[1, 2], [2, 1]])
    #expect(moves.compactMap { $0.conflict(rejecting: [0, 1]) } == [.duplicate, .missing])
    #expect(moves.compactMap { $0.conflict(rejecting: [2, 3]) } == [.missing, .duplicate])
    #expect(moves.compactMap { $0.conflict(rejecting: [0, 3]) }.isEmpty)

    let letters = Array("abcdefghijklmnopqrstuvwxyz")
    let n = DraftReview.groupLimit
    let tasks = (0..<n).map { "Read \(letters[$0 / 26])\(letters[$0 % 26])" }
    func rows(_ step: Int) -> String {
        tasks.indices.map { "\($0 + 1). " + tasks[($0 + step) % n] }.joined(separator: "\n")
    }
    let full = try await DraftReview.compare(rows(0), rows(1))
    let many = try #require(full)
    let links = many.taskMoves
    try #require(links.count == n)
    #expect(links.map(\.originalID) == Array(0..<n))
    #expect(links.map(\.proposedID) == [n - 1] + Array(0..<(n - 1)))
    #expect(links.compactMap { $0.conflict(rejecting: [0]) } == [.duplicate, .missing])
}

@Test func headingChangesCannotRemoveOrRepeatFixedTaskLabels() async throws {
    for gap in ["\n", "\r\n", "\u{2028}", "\u{85}"] {
        for headers in [["09:00 ", "13:00 "], ["1. ", "2. "], ["１、", "３、"]] {
            let old = ["Today", "Call the studio", "Send mail"]
            let new = ["Tomorrow", "Send mail", "Call the studio"]
            func draft(_ words: [String]) -> String {
                [words[0], headers[0] + words[1], headers[1] + words[2], "🧾 End."].joined(separator: gap)
            }
            for (before, after) in [(old, new), (new, old)] {
                let value = try await DraftReview.compare(draft(before), draft(after))
                let review = try #require(value)
                try #require(review.edits.map(\.line) == [1, 2, 3])
                #expect(review.edits.allSatisfy { $0.details.isEmpty })
                for mask in 0..<8 {
                    let keep = Set(before.indices.filter { mask & (1 << $0) != 0 })
                    let words = before.indices.map { keep.contains($0) ? before[$0] : after[$0] }
                    let preview = review.preview(rejecting: keep)
                    #expect(preview.text.utf8.elementsEqual(draft(words).utf8))
                    for edit in review.edits {
                        let actual = (preview.text as NSString).substring(with: preview.ranges[edit.id])
                        let expected = keep.contains(edit.id) ? edit.original : edit.proposed
                        #expect(actual.utf8.elementsEqual(expected.utf8))
                    }
                }
            }
        }
    }
}

@Test func ordinaryTaskMovesKeepIndependentOutsideWordsAndMeasurements() async throws {
    let old = ["前往", "清单", "07:00", "Verify the label!", "Call the studio？", "19 kg"]
    let new = ["返回", "日程", "09:00", "Call the studio？", "Verify the label!", "17lb"]
    for gap in ["\n", "\r", "\r\n", "\u{b}", "\u{c}", "\u{2029}"] {
        func page(_ x: [String]) -> String {
            [x[0], x[1], x[2], "09:00 " + x[3], "13:00 " + x[4], x[5], ""].joined(separator: gap)
        }
        let result = try await DraftReview.compare(page(old), page(new))
        let review = try #require(result)
        try #require(review.edits.map(\.line) == [1, 2, 3, 4, 5, 6])
        #expect(review.edits.map(\.details) == [[], [], .number, [], [], .number])
        for mask in 0..<64 {
            let keep = Set(old.indices.filter { mask & (1 << $0) != 0 })
            let wanted = page(old.indices.map { keep.contains($0) ? old[$0] : new[$0] })
            #expect(review.preview(rejecting: keep).text.utf8.elementsEqual(wanted.utf8))
        }
    }
}

@Test func matchingWordsInAFooterAndAnotherScheduleStayOnTheirOwnLines() async throws {
    let old = "本周安排\n01:00 准备餐具\n04:00 登记签收\n备注。\n\nPage 2\n1. 登记签收\n2. 准备餐具"
    let new = "明日安排\n01:00 登记签收\n04:00 准备餐具\n后续安排。\n\nPage 2\n1. 准备餐具\n2. 登记签收"
    let value = try await DraftReview.compare(old, new)
    let review = try #require(value)
    try #require(review.edits.map(\.line) == [1, 2, 3, 4, 7, 8])
    let expected = "明日安排\n01:00 准备餐具\n04:00 登记签收\n备注。\n\nPage 2\n1. 准备餐具\n2. 登记签收"
    #expect(review.preview(rejecting: [1, 2, 3]).text == expected)
    #expect(review.edits.allSatisfy { $0.details.isEmpty })
}

@Test func incompleteOrAmbiguousListsKeepOrdinaryWordChanges() async throws {
    let old = "Today\n1. Call Alex\n2. Call Jordan"
    let new = "Tomorrow\n1. Call Jordan\n2. Call Alex"
    for (x, y) in [("\n3. Call Alex", "\n3. Call Alex"), ("\n3. Review", ""), ("\n3. Review", "\n3. Examine")] {
        let value = try await DraftReview.compare(old + x, new + y)
        let review = try #require(value)
        #expect(review.edits.map(\.original).prefix(2) == ["Today", "Alex"])
        #expect(review.edits.contains { $0.details.contains(.number) } == y.isEmpty)
    }
    let middle = String(repeating: "\n1. Call Alex\n2. Call Jordan\n", count: 240)
    let value = try await DraftReview.compare("Today" + middle + "Review", "Tomorrow" + middle + "Send")
    let review = try #require(value)
    #expect(review.edits.map(\.original) == ["Today", "Review"])
    #expect(review.preview(rejecting: [1]).text == "Tomorrow" + middle + "Review")
}

@Test func movingUnchangedDetailsWithinASentenceCannotLoseOrDuplicateThem() async throws {
    let room = "https://room.invalid/live/bridge"
    let cases = [
        ("Meet at 09:00 in London.", "Meet in London at 09:00.", ["09:00", "London"]),
        ("Proposal, meeting, after, \(room), notes", "Proposal\nmeeting\n\(room)\nafter\nsummary", [room]),
        ("Title\r\n10:00\r\nGallery", "Title\r\nGallery\r\n10:00", ["10:00", "Gallery"]),
        ("下周三开会，时间是 09:30。\n请提前到场。", "请提前到场。\n下周三 09:30 开会。", ["09:30", "请提前到场"]),
        ("Join at \(room) and use PIN 5128.", "Use PIN 5128 to join at \(room)", [room, "5128"]),
        ("Your invoice for £325.50 is ready. Please review before noon.",
         "Please review your £325.50 invoice before noon.", ["£325.50", "invoice"]),
        ("取件号 EX-418 已发出，请在 17:45 前领取。", "请凭已发送的 EX-418 取件号，于 17:45 前领取。", ["EX-418", "17:45"])
    ]
    for (a, b, details) in cases {
        for (before, after) in [(a, b), (b, a)] {
            let value = try await DraftReview.compare(before, after)
            let result = try #require(value)
            try #require(result.edits.count < 8)
            #expect(result.preview().text == after)
            #expect(result.preview(rejecting: Set(result.edits.indices)).text == before)
            for mask in 0..<(1 << result.edits.count) {
                let keep = Set(result.edits.indices.filter { mask & (1 << $0) != 0 })
                let text = result.preview(rejecting: keep).text
                for detail in details {
                    #expect(text.components(separatedBy: detail).count == 2, "\(before) → \(after)")
                }
            }
        }
    }
}

@Test func rotatedTasksKeepTheirFixedNumbersAndIndividualChoices() async throws {
    for line in ["\n", "\r\n", "\u{2028}"] {
        let old = ["Review draft", "Ship", "Final budget approval"]
        let new = [old[2], old[0], old[1]]
        func rows(_ words: [String]) -> String {
            "1. \(words[0])\(line)3. \(words[1])\(line)5. \(words[2])"
        }
        let value = try await DraftReview.compare(rows(old), rows(new))
        let result = try #require(value)
        #expect(result.edits.map(\.line) == [1, 2, 3])
        #expect(result.edits.map { String($0.original) } == old)
        #expect(result.edits.map { String($0.proposed) } == new)
        #expect(result.edits.allSatisfy { $0.details.isEmpty })
        for mask in 0..<8 {
            let keep = Set(old.indices.filter { mask & (1 << $0) != 0 })
            let expected = rows(old.indices.map { keep.contains($0) ? old[$0] : new[$0] })
            #expect(result.preview(rejecting: keep).text.utf8.elementsEqual(expected.utf8))
        }
    }
}

@Test func aMixedTaskRotationDoesNotSwallowIndependentEditsOutsideIt() async throws {
    let old = "1. Read\n2. Call at 16:00\n3. Visit\n4. Send notes\n5. Approve"
    let new = "1. Reread\n2. Send notes\n3. Call at 16:00\n4. Visit\n5. Sign"
    let value = try await DraftReview.compare(old, new)
    let result = try #require(value)
    #expect(result.edits.map(\.line) == [1, 2, 5])
    #expect(result.edits.map(\.details) == [[], .number, []])
    #expect(result.preview(rejecting: [1]).text == "1. Reread\n2. Call at 16:00\n3. Visit\n4. Send notes\n5. Sign")
    #expect(result.preview(rejecting: [0, 2]).text == "1. Read\n2. Send notes\n3. Call at 16:00\n4. Visit\n5. Approve")
}

@Test func fixedTimesRemainLabelsWhenTheTasksChangePlaces() async throws {
    let before = "09:00 Meet design team\n13:00 Call budget group"
    let after = "09:00 Call budget group\n13:00 Meet design team"
    let value = try await DraftReview.compare(before, after)
    let result = try #require(value)
    #expect(result.edits.map(\.original) == ["Meet design team", "Call budget group"])
    #expect(result.edits.allSatisfy { $0.details.isEmpty })
}

@Test func rotatingTasksAcrossThreeFixedTimesPreservesAllLabels() async throws {
    let tasks = ["领取车钥匙", "Call the studio", "打包纸箱"]
    let rotated = [tasks[2], tasks[0], tasks[1]]
    for gap in ["\n", "\r\n", "\u{2028}"] {
        func schedule(_ labels: [String]) -> String {
            ["周六 · errands", "08:20 " + labels[0], "09:40 " + labels[1], "11:15 " + labels[2]].joined(separator: gap)
        }
        for (old, new) in [(tasks, rotated), (rotated, tasks)] {
            let value = try await DraftReview.compare(schedule(old), schedule(new))
            let review = try #require(value)
            try #require(review.edits.map(\.line) == [2, 3, 4])
            #expect(review.edits.map { String($0.original) } == old)
            #expect(review.edits.map { String($0.proposed) } == new)
            #expect(review.edits.allSatisfy { $0.details.isEmpty })
            for mask in 0..<8 {
                let keep = Set(old.indices.filter { mask & (1 << $0) != 0 })
                let expected = schedule(old.indices.map { keep.contains($0) ? old[$0] : new[$0] })
                #expect(review.preview(rejecting: keep).text.utf8.elementsEqual(expected.utf8))
            }
        }
    }
}

@Test func aRotationWithChangedTimesOrQualifiedValuesStillRequiresReview() async throws {
    let cases: [(String, String, ReviewDetails)] = [
        ("领取车钥匙", "09:30", .number),
        ("AM Confirm", "09:40", .number),
        ("P.M. Rest", "09:40", .number),
        ("CET Send", "09:40", .number),
        ("晚上开会", "09:40", .number),
        ("Pay $12.90", "09:40", .number),
        ("Open https://events.invalid/meet/room", "09:40", .link)
    ]
    for (first, nextTime, cue) in cases {
        let old = "08:20 \(first)\n09:40 Call the studio\n11:15 打包纸箱"
        let new = "08:20 Call the studio\n\(nextTime) 打包纸箱\n11:15 \(first)"
        for (before, after) in [(old, new), (new, old)] {
            let value = try await DraftReview.compare(before, after)
            let review = try #require(value)
            #expect(review.edits.contains { $0.details.contains(cue) }, "\(before) → \(after)")
            #expect(review.preview().text.utf8.elementsEqual(after.utf8))
            let keep = Set(review.edits.indices)
            #expect(review.preview(rejecting: keep).text.utf8.elementsEqual(before.utf8))
        }
    }
}

@Test func swappedTasksCanDifferInLengthOnEitherSideOfAFixedTime() async throws {
    let short = "Review", long = "Ship final proposal today"
    for gap in ["\n", "\r\n", "\u{2028}", "\t", " | ", "；"] {
        for trailing in [true, false] {
            func rows(_ first: String, _ second: String) -> String {
                trailing ? "\(first) 09:00\(gap)\(second) 13:00" : "09:00 \(first)\(gap)13:00 \(second)"
            }
            for (x, y) in [(short, long), (long, short)] {
                let value = try await DraftReview.compare(rows(x, y), rows(y, x))
                let result = try #require(value)
                #expect(result.edits.map { String($0.original) } == [x, y])
                #expect(result.edits.allSatisfy { $0.details.isEmpty })
                #expect(result.preview(rejecting: [0]).text == rows(x, x))
                #expect(result.preview(rejecting: [1]).text == rows(y, y))
            }
        }
    }
}

@Test func tradingPlacesWithAPINMarksBothTheLinkAndTheNumber() async throws {
    let link = "https://room.invalid/live/bridge"
    let a = "Join at \(link) and use PIN 5128.", b = "Use PIN 5128 to join at \(link)"
    for (before, after) in [(a, b), (b, a)] {
        let value = try await DraftReview.compare(before, after)
        let result = try #require(value)
        #expect(result.edits.map(\.details) == [[.number, .link]])
        #expect(result.preview(rejecting: [0]).text == before)
    }
}

@Test func wholeSentencesAndParagraphsRotateAsOneChoice() async throws {
    let heading = "🗒️ Plans\r\n\r\n"
    for (pieces, gap) in [
        (["Send the parcel.", "Check the mailbox."], " "),
        (["准备 16 份讲义。", "提前检查麦克风。"], "\n\n"),
        (["Bring the chair.", "Clean the table.", "Close the window."], "\r\n\r\n"),
        (["核对封面", "Proofread the copy.", "印样稿"], "\u{2028}"),
        (["Préparer le cafe\u{301}.", "Call the 👩🏽‍💻 team."], "\n")
    ] {
        let old = pieces.joined(separator: gap)
        let new = (Array(pieces.dropFirst()) + [pieces[0]]).joined(separator: gap)
        for (a, b) in [(old, new), (new, old)] {
            let before = heading + a + "\n\nDone.", after = heading + b + "\n\nDone."
            let value = try await DraftReview.compare(before, after)
            let review = try #require(value)
            try #require(review.edits.count == 1, "\(before) → \(after)")
            let edit = review.edits[0]
            #expect(edit.line == 3 && !review.grouped)
            #expect(edit.details.contains(.number) == old.contains("16"))
            for keep in [false, true] {
                let result = review.preview(rejecting: keep ? [0] : [])
                #expect(result.text.utf8.elementsEqual((keep ? before : after).utf8))
                let range = try #require(result.ranges.first)
                let text = (result.text as NSString).substring(with: range)
                #expect(text.utf8.elementsEqual((keep ? edit.original : edit.proposed).utf8))
            }
        }
    }
}

@Test func partialMovesAndIndependentFieldsRemainSeparate() async throws {
    for (a, b) in [
        ("Red.\n\nBlue.", "Blue.\n\nRed."),
        ("Read the draft. Check the room.pdf", "Check the room. Read the draft.pdf"),
        ("Walk to the market.\nWalk to the bridge.", "Walk to the bridge.\nWalk to the market."),
        ("Visit on June 3.\nPay €20.", "Pay €20.\nVisit on June 3."),
        ("Use 12 cups.\nUse 15 cups.", "Use 15 cups.\nUse 12 cups."),
        ("Bring 2 chairs.\nPack 3 bags.", "Pack 3 bags.\nBring 2 chairs."),
        ("Team A\tCall home.\nTeam B\tSend mail.", "Team B\tSend mail.\nTeam A\tCall home."),
        ("Visit the cafe\u{301}\u{323}.\nMail the form.", "Mail the form.\nVisit the cafe\u{323}\u{301}."),
        ("Check the room.\n\nBuy some paint.", "Buy some paint.\r\nCheck the room.")
    ] {
        let value = try await DraftReview.compare(a, b)
        let review = try #require(value)
        #expect(review.edits.count > 1, "\(a) → \(b)")
        #expect(review.preview().text.utf8.elementsEqual(b.utf8))
        #expect(review.preview(rejecting: Set(review.edits.indices)).text.utf8.elementsEqual(a.utf8))
    }
}
