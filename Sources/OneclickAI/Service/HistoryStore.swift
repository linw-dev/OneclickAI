import Foundation
import SwiftUI

@MainActor
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()
    static let capacity = 100
    private(set) var revision: UInt64 = 0
    @Published private(set) var isDamaged = false

    @Published private(set) var items: [HistoryRecord] {
        didSet {
            cachedStatistics = nil
            revision &+= 1
            if items.isEmpty {
                store.removeValue(for: PreferenceKeys.historyRecords)
            } else {
                store.saveCodable(items, forKey: PreferenceKeys.historyRecords)
            }
        }
    }

    @Published private var recordingPreference: Bool {
        didSet { store.set(recordingPreference, for: PreferenceKeys.recordHistory) }
    }

    var isRecording: Bool {
        get { recordingPreference && !isDamaged }
        set {
            guard !isDamaged, recordingPreference != newValue else { return }
            recordingGeneration &+= 1
            recordingPreference = newValue
        }
    }

    /// Capture at the user's action, before scheduling selection capture or a request.
    /// Pausing or clearing history invalidates pending writes, even after a restart of recording.
    @MainActor
    struct Recorder {
        fileprivate let history: HistoryStore
        fileprivate let generation: UInt64

        func add(_ record: @autoclosure () -> HistoryRecord) {
            guard generation == history.recordingGeneration else { return }
            history.add(record())
        }
    }

    private var recordingGeneration: UInt64 = 0
    var recorder: Recorder? {
        isRecording ? Recorder(history: self, generation: recordingGeneration) : nil
    }

    private let store: UserDefaultsStore
    private var cachedStatistics: (range: StatusMenuTrendRange, calendar: Calendar, day: Date, value: HistoryStatistics)?

    init(store: UserDefaultsStore = .shared) {
        self.store = store
        recordingPreference = store.bool(for: PreferenceKeys.recordHistory, default: false)
        do {
            let saved = try store.readConfiguration([HistoryRecord].self, forKey: PreferenceKeys.historyRecords) ?? []
            var seen = Set<UUID>()
            items = saved.prefix(Self.capacity).filter { seen.insert($0.id).inserted }
        } catch {
            // An unreadable archive must not become an empty list that is
            // silently overwritten on the next successful cross-app action.
            items = []
            isDamaged = true
        }
    }

    func statistics(for range: StatusMenuTrendRange, now: Date = Date(), calendar: Calendar = .current) -> HistoryStatistics {
        let day = calendar.startOfDay(for: now)
        if let cachedStatistics, cachedStatistics.range == range,
           cachedStatistics.calendar == calendar, cachedStatistics.day == day {
            return cachedStatistics.value
        }
        let value = HistoryStatistics(items: items, range: range, now: now, calendar: calendar)
        cachedStatistics = (range, calendar, day, value)
        return value
    }

    /// Do not construct a record or analyze its language when recording is off.
    func add(_ record: @autoclosure () -> HistoryRecord) {
        guard isRecording else { return }
        let latest = record()
        items = [latest] + items.lazy.filter { $0.id != latest.id }.prefix(Self.capacity - 1)
    }

    func clear() {
        recordingGeneration &+= 1
        if isDamaged {
            recordingPreference = false
            isDamaged = false
        }
        items = []
    }

    func delete(_ record: HistoryRecord) {
        guard !isDamaged, let index = items.firstIndex(where: { $0.id == record.id }) else { return }
        items.remove(at: index)
    }
}
