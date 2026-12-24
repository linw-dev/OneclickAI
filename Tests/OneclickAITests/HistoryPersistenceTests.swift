import Foundation
import Testing
@testable import OneclickAI

@MainActor
private final class MemoryHistory: HistoryStorage {
    var recording = true
    var archive: Data?
    var writes = 0
    var removals = 0

    func readConfiguration<T: Decodable>(_ type: T.Type, forKey key: String) throws -> T? {
        #expect(key == PreferenceKeys.historyRecords)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try archive.map { try decoder.decode(type, from: $0) }
    }

    func bool(for key: String, default fallback: Bool) -> Bool {
        #expect(key == PreferenceKeys.recordHistory)
        return recording
    }

    func set(_ value: Bool, for key: String) {
        #expect(key == PreferenceKeys.recordHistory)
        recording = value
    }

    func set(_ value: Data, for key: String) {
        #expect(key == PreferenceKeys.historyRecords)
        archive = value
        writes += 1
    }

    func removeValue(for key: String) {
        #expect(key == PreferenceKeys.historyRecords)
        archive = nil
        removals += 1
    }
}

// Hold the first snapshot until the test has changed the current state.
@MainActor
private final class DelayedEncoder {
    private enum Failure: Error { case simulated }
    private let gate = AsyncStream.makeStream(of: Bool.self)
    private(set) var active = 0
    private(set) var calls = 0

    func encode(_ items: [HistoryRecord]) async throws -> Data {
        #expect(active == 0)
        active += 1
        defer { active -= 1 }
        calls += 1
        if calls == 1 {
            var iterator = gate.stream.makeAsyncIterator()
            guard await iterator.next() == true else { throw Failure.simulated }
        }
        return try UserDefaultsStore.makeEncoder().encode(items)
    }

    func release(failing: Bool = false) {
        gate.continuation.yield(!failing)
        gate.continuation.finish()
    }
}

@MainActor
struct HistoryPersistenceTests {
    private let fixture = HistoryFixture()
    private let memory = MemoryHistory()
    private let worker = DelayedEncoder()

    private func waitForFirstSnapshot() async throws {
        try await waitForAppState { worker.calls == 1 }
    }

    private func large(_ index: Int) -> HistoryRecord {
        var record = fixture.item(index)
        record.outputText = String(repeating: "🌱", count: 262_144)
        return record
    }

    private func archive(_ records: [HistoryRecord]) throws -> Data {
        // Encoding used by existing installations.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(records)
    }

    @Test func smallWritesAreImmediatelyReadableAndUseTheExistingFormat() throws {
        var old = fixture.item(0)
        old.sourceText = " Cafe\u{301}\r\n春季 https://example.invalid/ "
        memory.archive = try archive([old])
        let history = HistoryStore(store: memory)
        let new = fixture.item(1)
        history.recorder?.add(new)
        #expect(!history.isEncoding && memory.writes == 1)
        let expected = try archive([new, old])
        #expect(memory.archive == expected)
        #expect(HistoryStore(store: memory).items == [new, old])
        history.flushPendingWrites()
        #expect(memory.writes == 1)
    }

    @Test func disabledHistoryDoesNotConstructRecordsOrRewriteExistingData() throws {
        memory.recording = false
        let original = try archive([large(0)])
        memory.archive = original
        let history = HistoryStore(store: memory)
        var built = false
        func ignored() -> HistoryRecord {
            built = true
            return large(1)
        }
        let captured = history.recorder
        history.add(ignored())
        history.isRecording = true
        captured?.add(ignored())
        history.isRecording = false
        history.flushPendingWrites()
        #expect(!built && !history.isEncoding && history.items.count == 1)
        #expect(memory.writes == 0 && memory.archive == original)
    }

    @Test func totalBytesChooseTheBackgroundPathEvenForASmallAddition() async throws {
        let existing = (0..<8).map { index in
            var record = fixture.item(index)
            record.sourceText = String(repeating: "a", count: 65_536)
            record.outputText = String(repeating: "b", count: 65_536)
            return record
        }
        memory.archive = try archive(existing)
        let history = HistoryStore(store: memory)
        let next = fixture.item(8)
        history.add(next)
        #expect(history.isEncoding && memory.writes == 0)
        try await waitForAppState { !history.isEncoding }
        let expected = try archive([next] + existing)
        #expect(memory.archive == expected && memory.writes == 1)
        #expect(HistoryStore(store: memory).items == history.items)
    }

    private nonisolated static func checkWorkerThread() {
        #expect(!Thread.isMainThread)
    }

    @Test func backgroundWorkDoesNotRetainTheHistoryStore() async throws {
        var history: HistoryStore? = HistoryStore(store: memory) { [worker] records in
            Self.checkWorkerThread()
            return try await worker.encode(records)
        }
        let released = { [weak history] in history == nil }
        history?.add(large(0))
        try await waitForFirstSnapshot()
        history = nil
        #expect(released())
        worker.release()
        try await waitForAppState { worker.active == 0 }
        #expect(memory.archive == nil)
    }

    @Test(arguments: ["clear", "pause", "quit", "burst"])
    func immediateChangesSkipUnnecessarySnapshots(action: String) async throws {
        let history = HistoryStore(store: memory, encode: worker.encode)
        history.add(large(0))
        switch action {
        case "clear": history.clear()
        case "pause": history.isRecording = false
        case "quit": history.flushPendingWrites()
        default:
            for index in 1...10 { history.add(fixture.item(index)) }
        }
        worker.release()
        try await waitForAppState { !history.isEncoding }
        #expect(worker.calls == (action == "burst" ? 1 : 0))
        #expect(memory.writes == (action == "clear" ? 0 : 1))
        #expect(HistoryStore(store: memory).items == history.items)
    }

    @Test func burstCoalescesIntoOneFinalSnapshotAndHonorsCapacity() async throws {
        let history = HistoryStore(store: memory, encode: worker.encode)
        history.add(large(0))
        try await waitForFirstSnapshot()
        let more = (1...120).map { index in
            var record = fixture.item(index)
            record.outputText = String(repeating: "文", count: 4_096)
            return record
        }
        for record in more { history.add(record) }
        #expect(history.items.count == 100 && history.isEncoding && memory.writes == 0)
        worker.release()
        try await waitForAppState { !history.isEncoding }
        #expect(worker.calls == 2)
        let expected = try archive(Array(more.reversed().prefix(100)))
        #expect(memory.writes == 1 && memory.archive == expected)
    }

    @Test(arguments: [false, true])
    func sameIDKeepsLatestTextWhenAnOlderSnapshotReturns(largeUpdate: Bool) async throws {
        let history = HistoryStore(store: memory, encode: worker.encode)
        var record = large(0)
        history.add(record)
        try await waitForFirstSnapshot()
        record.outputText = largeUpdate ? record.outputText + "!" : "small replacement"
        history.add(record)
        #expect(memory.writes == (largeUpdate ? 0 : 1))
        worker.release()
        try await waitForAppState { !history.isEncoding }
        #expect(worker.calls == (largeUpdate ? 2 : 1))
        #expect(memory.writes == 1)
        #expect(HistoryStore(store: memory).items == [record])
    }

    @Test(arguments: ["none", "small", "large"])
    func clearRemovesKeyImmediatelyAndRejectsOldReplies(next: String) async throws {
        let history = HistoryStore(store: memory, encode: worker.encode)
        history.add(fixture.item(0))
        let previous = try #require(history.recorder)
        previous.add(large(1))
        try await waitForFirstSnapshot()
        history.clear()
        #expect(memory.archive == nil && memory.removals == 1)
        previous.add(large(2))
        #expect(history.items.isEmpty)
        let expected = next == "none" ? [] : [next == "large" ? large(3) : fixture.item(3)]
        for record in expected { history.recorder?.add(record) }
        worker.release()
        try await waitForAppState { !history.isEncoding }
        #expect(HistoryStore(store: memory).items == expected)
        #expect(memory.writes == (expected.isEmpty ? 1 : 2))
        #expect(memory.removals == 1)
    }

    @Test(arguments: [false, true])
    func deletePersistsRemainingRowsBeforeOldTaskReturns(deleteLast: Bool) async throws {
        let history = HistoryStore(store: memory, encode: worker.encode)
        let record = large(0)
        history.add(record)
        try await waitForFirstSnapshot()
        let other = large(1)
        if !deleteLast { history.add(other) }
        history.delete(record)
        let expected = deleteLast ? [] : [other]
        #expect(HistoryStore(store: memory).items == expected)
        worker.release()
        try await waitForAppState { !history.isEncoding }
        #expect(HistoryStore(store: memory).items == expected)
        #expect(memory.removals == (deleteLast ? 1 : 0) && memory.writes == (deleteLast ? 0 : 1))
    }

    @Test func pauseFlushesAcceptedRecordsAndResumeCannotAdmitOldReplies() async throws {
        let history = HistoryStore(store: memory, encode: worker.encode)
        let previous = try #require(history.recorder)
        let accepted = large(0)
        previous.add(accepted)
        try await waitForFirstSnapshot()
        history.isRecording = false
        #expect(!memory.recording && memory.writes == 1)
        #expect(HistoryStore(store: memory).items == [accepted])
        var built = false
        func ignored() -> HistoryRecord {
            built = true
            return fixture.item(1)
        }
        history.add(ignored())
        history.recorder?.add(ignored())
        history.isRecording = true
        previous.add(ignored())
        #expect(!built)
        let current = fixture.item(2)
        history.recorder?.add(current)
        worker.release(failing: true)
        try await waitForAppState { !history.isEncoding }
        #expect(memory.writes == 2 && !history.saveFailed && memory.recording)
        #expect(HistoryStore(store: memory).items == [current, accepted])
    }

    @Test(arguments: [false, true], [false, true])
    func quitFlushSavesOnceEvenIfTheWorkerFinishesLater(failing: Bool, newerReply: Bool) async throws {
        let history = HistoryStore(store: memory, encode: worker.encode)
        let accepted = large(0)
        history.add(accepted)
        try await waitForFirstSnapshot()
        let latest = fixture.item(1)
        if newerReply { history.add(latest) }
        history.flushPendingWrites()
        history.flushPendingWrites()
        #expect(memory.writes == 1 && history.isEncoding)
        #expect(HistoryStore(store: memory).items == (newerReply ? [latest, accepted] : [accepted]))
        worker.release(failing: failing)
        try await waitForAppState { !history.isEncoding }
        #expect(memory.writes == 1 && !history.saveFailed)
    }

    @Test(arguments: ["flush", "add", "clear"])
    func encodingFailurePreservesPreviousBytesWithoutRetryingInALoop(recovery: String) async throws {
        let history = HistoryStore(store: memory, encode: worker.encode)
        history.add(fixture.item(0))
        let original = memory.archive
        history.add(large(1))
        try await waitForFirstSnapshot()
        worker.release(failing: true)
        try await waitForAppState { !history.isEncoding }
        #expect(history.saveFailed && memory.archive == original && memory.writes == 1)
        #expect(worker.calls == 1)
        switch recovery {
        case "flush": history.flushPendingWrites()
        case "clear": history.clear()
        default:
            history.add(fixture.item(2))
            try await waitForAppState { !history.isEncoding }
        }
        #expect(!history.saveFailed && memory.writes == (recovery == "clear" ? 1 : 2))
        #expect(HistoryStore(store: memory).items == history.items)
    }

    @Test func damagedArchiveRemainsReadOnlyThroughPauseAndExit() {
        let damaged = Data("unknown format".utf8)
        memory.archive = damaged
        let history = HistoryStore(store: memory)
        history.isRecording = false
        history.isRecording = true
        history.add(large(0))
        history.delete(fixture.item(0))
        history.flushPendingWrites()
        #expect(history.isDamaged && !history.isRecording && !history.isEncoding)
        #expect(memory.archive == damaged && memory.writes == 0 && memory.removals == 0)
        history.clear()
        #expect(!history.isDamaged && !memory.recording && memory.archive == nil)
    }
}
