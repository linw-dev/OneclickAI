import Foundation
import OneclickReview
import Testing

struct MeasurementLabelTests {
    private func review(_ a: String, _ b: String) async throws -> DraftReview {
        let value = try await DraftReview.compare(a, b)
        return try #require(value)
    }

    @Test func readingsAndLabelsRemainSeparateInBothDirections() async throws {
        let prefix = "e\u{301}🍵\r\n"
        for (old, new, x, y) in [
            ("目标均速", "建议速度", "16 km/h", "5 m/s"),
            ("目标低温", "实际温度", "−10°C", "+4°C"),
            ("測得繩長", "預留長度", "120厘米", "1.5米"),
            ("整车自重", "运输重量", "16 kg", "5 lb"),
            ("车速", "速度", "35 km/h", "14 m/s")
        ] {
            for (a, b, m, n) in [(old, new, x, y), (new, old, y, x)] {
                let r = try await review(prefix + a + m + "。", prefix + b + n + "。")
                #expect(!r.grouped)
                #expect(r.edits.map(\.details) == [[], .number])
                #expect(r.edits.map(\.line) == [2, 2])
                for (ids, label, value) in [([Int](), b, n), ([0], a, n), ([1], b, m), ([0, 1], a, m)] {
                    let preview = r.preview(rejecting: Set(ids))
                    let expected = prefix + label + value + "。"
                    #expect(preview.text.utf8.elementsEqual(expected.utf8))
                    #expect(preview.ranges == [
                        NSRange(location: prefix.utf16.count, length: label.utf16.count),
                        NSRange(location: (prefix + label).utf16.count, length: value.utf16.count)
                    ])
                }
            }
        }
    }

    @Test func otherWordingStaysIndependentlySelectable() async throws {
        let r = try await review("起点车速16 km/h", "终点速度5 m/s")
        #expect(r.edits.map(\.details) == [[], [], .number])
        #expect(r.preview(rejecting: [0, 2]).text == "起点速度16 km/h")
        #expect(r.preview(rejecting: [1]).text == "终点车速5 m/s")
        let plain = try await review("甲和乙", "丙和丁")
        #expect(plain.preview(rejecting: [0]).text == "甲和丁")
        #expect(plain.preview(rejecting: [1]).text == "丙和乙")
        let day = try await review("周一净重16 kg", "周二净重量5 lb")
        #expect(day.edits.first?.original == "一")
        #expect(day.edits.first?.proposed == "二")
        let qualifier = try await review("参考重16 kg", "估计重约5 lb")
        #expect(qualifier.preview(rejecting: [1]).text == "估计重16 kg")
    }

    @Test func neighboringTasksKeepTheirMoveIDs() async throws {
        let a = "\n09:00 灯光\n10:00 音响\n11:00 座位"
        let b = "\n09:00 座位\n10:00 灯光\n11:00 音响"
        let r = try await review("目标均速16 km/h" + a, "建议速度5 m/s" + b)
        #expect(r.taskMoves.map { [$0.originalID, $0.proposedID] } == [[2, 3], [3, 4], [4, 2]])
        #expect(r.preview(rejecting: [1]).text == "建议速度16 km/h" + b)
        #expect(r.preview(rejecting: [2, 3, 4]).text == "建议速度5 m/s" + a)
    }

    @Test func compactListsRespectTheEditBudget() async throws {
        func rows(_ count: Int) async throws -> DraftReview {
            try await review(String(repeating: "车速1m/s\n", count: count),
                             String(repeating: "速度2m/s\n", count: count))
        }
        let limit = DraftReview.groupLimit / 2
        let exact = try await rows(limit)
        #expect(!exact.grouped)
        #expect(exact.edits.count == DraftReview.groupLimit)
        let keep = Set(exact.edits.filter { $0.details == .number }.map(\.id))
        #expect(exact.preview(rejecting: keep).text == String(repeating: "速度1m/s\n", count: limit))
        let over = try await rows(limit + 1)
        #expect(over.grouped)
        #expect(over.edits.count <= DraftReview.groupLimit)
    }
}
