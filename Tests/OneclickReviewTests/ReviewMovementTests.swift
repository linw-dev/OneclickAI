import Foundation
import OneclickReview
import Testing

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
