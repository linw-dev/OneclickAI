import Foundation
import OSLog
import SwiftUI

@MainActor
protocol HistoryStorage: AnyObject {
    func readConfiguration<T: Decodable>(_ type: T.Type, forKey key: String) throws -> T?
    func bool(for key: String, default fallback: Bool) -> Bool
    func set(_ value: Bool, for key: String)
    func set(_ value: Data, for key: String)
    func removeValue(for key: String)
}

extension UserDefaultsStore: HistoryStorage {}

@MainActor
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()
    static let capacity = 100
    private(set) var revision: UInt64 = 0
    @Published private(set) var isDamaged = false
    @Published private(set) var saveFailed = false

    @Published private(set) var items: [HistoryRecord] {
        didSet {
            cachedStatistics = nil
            revision &+= 1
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
            if !newValue { flushPendingWrites() }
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

    typealias BackgroundEncoder = @Sendable ([HistoryRecord]) async throws -> Data
    private let store: any HistoryStorage
    private let encode: BackgroundEncoder
    private var savedRevision: UInt64 = 0
    private(set) var isEncoding = false
    private var cachedStatistics: (range: StatusMenuTrendRange, calendar: Calendar, day: Date, value: HistoryStatistics)?

    init(store: any HistoryStorage = UserDefaultsStore.shared,
         encode: @escaping BackgroundEncoder = { try UserDefaultsStore.makeEncoder().encode($0) }) {
        self.store = store
        self.encode = encode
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
        save()
    }

    func clear() {
        recordingGeneration &+= 1
        if isDamaged {
            recordingPreference = false
            isDamaged = false
        }
        items = []
        flushPendingWrites()
    }

    func delete(_ record: HistoryRecord) {
        guard !isDamaged, let index = items.firstIndex(where: { $0.id == record.id }) else { return }
        items.remove(at: index)
        flushPendingWrites()
    }

    // Count text across the entire archive. Adding a short reply can still
    // require encoding several large documents from earlier invocations.
    private var needsBackgroundEncoding: Bool {
        var remaining = 1_024 * 1_024
        for item in items {
            remaining -= item.sourceText.utf8.count + item.outputText.utf8.count + item.notes.utf8.count
            remaining -= item.applicationName.utf8.count + item.bundleIdentifier.utf8.count
            remaining -= item.agentName.utf8.count + item.serviceName.utf8.count + item.detectedLanguage.utf8.count
            if remaining <= 0 { return true }
        }
        return false
    }

    private func save() {
        guard needsBackgroundEncoding else { return flushPendingWrites() }
        // While encoding, items itself holds the next state. Don't enqueue
        // a new copy of the archive on every arrival.
        guard !isEncoding else { return }
        isEncoding = true
        Task { [weak self] in
            guard let task = self?.startEncoding() else { return }
            let (data, revision) = await task.value
            self?.finishedEncoding(data, revision: revision)
        }
    }

    // Take the snapshot on the next main actor turn. An immediate flush
    // or clear can avoid allocating a second large JSON buffer altogether.
    private func startEncoding() -> Task<(Data?, UInt64), Never>? {
        guard savedRevision != revision else {
            isEncoding = false
            return nil
        }
        return Task.detached(priority: .utility) { [items, revision, encode] in
            (try? await encode(items), revision)
        }
    }

    private func finishedEncoding(_ data: Data?, revision snapshot: UInt64) {
        isEncoding = false
        // A pause, deletion or normal exit may have saved this very revision.
        guard !isDamaged, savedRevision != revision else { return }
        guard snapshot == revision else { return save() }
        commit(data)
    }

    /// Persist accepted changes before pausing, deleting or quitting, even if
    /// a worker is still encoding. Never wait on a callback to the main actor.
    func flushPendingWrites() {
        guard !isDamaged, savedRevision != revision else { return }
        if items.isEmpty {
            store.removeValue(for: PreferenceKeys.historyRecords)
            savedRevision = revision
            if saveFailed { saveFailed = false }
        } else {
            commit(try? UserDefaultsStore.makeEncoder().encode(items))
        }
    }

    private func commit(_ data: Data?) {
        guard let data else {
            // Keep the last valid archive and retry on the next change or flush.
            // Encoding errors can contain the user's text.
            Logger().error("History encoding failed. Previous archive preserved.")
            saveFailed = true
            return
        }
        store.set(data, for: PreferenceKeys.historyRecords)
        savedRevision = revision
        if saveFailed { saveFailed = false }
    }
}
