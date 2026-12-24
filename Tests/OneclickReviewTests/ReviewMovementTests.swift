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
