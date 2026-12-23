import Foundation
import SwiftUI

@MainActor
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()
    static let capacity = 100

    @Published private(set) var items: [HistoryRecord] {
        didSet {
            cachedStatistics = nil
            if items.isEmpty {
                store.removeValue(for: PreferenceKeys.historyRecords)
            } else {
                store.saveCodable(items, forKey: PreferenceKeys.historyRecords)
            }
        }
    }

    @Published var isRecording: Bool {
        didSet { store.set(isRecording, for: PreferenceKeys.recordHistory) }
    }

    private let store: UserDefaultsStore
    private var cachedStatistics: (range: StatusMenuTrendRange, calendar: Calendar, day: Date, value: HistoryStatistics)?

    init(store: UserDefaultsStore = .shared) {
        self.store = store
        isRecording = store.bool(for: PreferenceKeys.recordHistory, default: false)
        let saved = store.loadCodable([HistoryRecord].self, forKey: PreferenceKeys.historyRecords, default: [])
        items = Array(saved.prefix(Self.capacity))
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
        items = [record()] + items.prefix(Self.capacity - 1)
    }

    func clear() {
        items = []
    }

    func delete(_ record: HistoryRecord) {
        items.removeAll { $0.id == record.id }
    }
}
