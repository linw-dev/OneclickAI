import Foundation
import Testing
@testable import OneclickAI

@MainActor
@Test(arguments: ["off-on", "pause-resume", "clear", "pause"])
func historyDoesNotSaveRepliesFromOutsideTheCurrentSession(change: String) async {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let history = HistoryStore(store: fixture.store)
    history.isRecording = change != "off-on"
    let old = HistoryFixture().item(0)
    let late = HistoryFixture().item(1)
    history.add(old)
    var built = false
    func build() -> HistoryRecord {
        built = true
        return late
    }
    // Capture once, then change the preference before the main actor resumes.
    let recorder = history.recorder
    let pending = Task { @MainActor in recorder?.add(build()) }
    switch change {
    case "off-on": history.isRecording = true
    case "pause-resume":
        history.isRecording = false
        history.isRecording = true
    case "clear": history.clear()
    default: history.isRecording = false
    }
    await pending.value
    let expected = change == "pause-resume" || change == "pause" ? [old.id] : []
    #expect(!built)
    #expect(history.items.map(\.id) == expected)
    #expect(HistoryStore(store: fixture.store).items.map(\.id) == expected)
    if change == "clear" { #expect(fixture.defaults.object(forKey: PreferenceKeys.historyRecords) == nil) }
    history.isRecording = true
    let fresh = HistoryFixture().item(2)
    history.recorder?.add(fresh)
    #expect(history.items.map(\.id) == [fresh.id] + expected)
}

@MainActor
@Test func concurrentHistoryWritesSurviveUnrelatedChangesButNotClear() async throws {
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let history = HistoryStore(store: fixture.store)
    history.isRecording = true
    let first = try #require(history.recorder)
    let second = try #require(history.recorder)
    let records = (0..<3).map { HistoryFixture().item($0) }
    let pending = Task { @MainActor in first.add(records[0]) }
    second.add(records[1])
    history.isRecording = true
    history.delete(records[1])
    await pending.value
    #expect(history.items == [records[0]])
    history.clear()
    second.add(records[2])
    #expect(history.items.isEmpty && history.isRecording)
    #expect(HistoryStore(store: fixture.store).items.isEmpty)
}
