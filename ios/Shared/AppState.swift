import Foundation
import Combine
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Settings, completed prayers and the shared schedule.
///
/// Everything is kept in local defaults (the App Group on iPhone and iPad, so
/// the widget can read it) and mirrored to iCloud key-value storage, which
/// carries it between the person's iPhone, iPad and Watch.
@MainActor
final class AppState: ObservableObject {
    @Published private(set) var preferences = Preferences()
    @Published private(set) var completions = Completions()
    @Published private(set) var schedule: ScheduleCache?
    @Published private(set) var name = ""

    /// A stable random id for this person in a circle. Not tied to their Apple account.
    private(set) var memberID = ""

    private let local = Storage.local
    private let cloud = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { [weak self] note in
            let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            Task { @MainActor in self?.pull(keys) }
        }
        cloud.synchronize()
        pull(Array(cloud.dictionaryRepresentation.keys))
        load()
        if memberID.isEmpty {
            memberID = UUID().uuidString
            write(Storage.memberKey, memberID)
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    func save(_ value: Preferences) {
        preferences = value
        if let data = try? JSONEncoder().encode(value) { write(Storage.preferencesKey, data) }
    }

    func save(name value: String) {
        name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        write(Storage.nameKey, name)
    }

    func save(_ value: ScheduleCache) {
        guard value != schedule else { return }
        schedule = value
        if let data = try? JSONEncoder().encode(value) { write(Storage.scheduleKey, data) }
    }

    func toggle(_ prayer: Prayer, on day: Int32) {
        completions.toggle(prayer, on: day)
        let bucket = Storage.bucket(day)
        let days = completions.masks.filter { Storage.bucket($0.key) == bucket }
        write(Storage.doneKey(bucket), Storage.encode(days))
    }

    /// Copies what changed on another device into local storage.
    private func pull(_ keys: [String]) {
        for key in keys where Storage.synced(key) {
            if let value = cloud.object(forKey: key) { local.set(value, forKey: key) } else { local.removeObject(forKey: key) }
        }
        if !keys.isEmpty {
            load()
            reloadWidgets()
        }
    }

    private func load() {
        let snapshot = Storage.read(local)
        preferences = snapshot.preferences
        completions = snapshot.completions
        schedule = snapshot.schedule
        name = local.string(forKey: Storage.nameKey) ?? ""
        memberID = local.string(forKey: Storage.memberKey) ?? ""
    }

    private func write(_ key: String, _ value: Any) {
        local.set(value, forKey: key)
        cloud.set(value, forKey: key)
        reloadWidgets()
    }

    private func reloadWidgets() {
        #if canImport(WidgetKit) && os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}

/// The stored form, also read directly by the widget.
enum Storage {
    static let preferencesKey = "prefs"
    static let scheduleKey = "schedule"
    static let nameKey = "name"
    static let memberKey = "member"

    struct Snapshot {
        var preferences = Preferences()
        var completions = Completions()
        var schedule: ScheduleCache?
    }

    /// The App Group named in Info.plist, or the app's own defaults without one.
    static var local: UserDefaults {
        let group = Bundle.main.object(forInfoDictionaryKey: "SalatAppGroup") as? String
        return group.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    /// Completions are stored in 32-day buckets so one change rewrites little.
    static func bucket(_ day: Int32) -> Int32 { day >> 5 }
    static func doneKey(_ bucket: Int32) -> String { "done.\(bucket)" }
    static func synced(_ key: String) -> Bool {
        key.hasPrefix("done.") || [preferencesKey, scheduleKey, nameKey, memberKey].contains(key)
    }

    static func encode(_ days: [Int32: UInt8]) -> Data {
        let keyed = Dictionary(uniqueKeysWithValues: days.map { (String($0.key), Int($0.value)) })
        return (try? JSONEncoder().encode(keyed)) ?? Data()
    }

    static func read(_ defaults: UserDefaults) -> Snapshot {
        var snapshot = Snapshot()
        if let data = defaults.data(forKey: preferencesKey),
           let value = try? JSONDecoder().decode(Preferences.self, from: data) {
            snapshot.preferences = value
        }
        if let data = defaults.data(forKey: scheduleKey) {
            snapshot.schedule = try? JSONDecoder().decode(ScheduleCache.self, from: data)
        }
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix("done.") {
            guard let data = value as? Data,
                  let days = try? JSONDecoder().decode([String: Int].self, from: data) else { continue }
            for (day, mask) in days {
                if let day = Int32(day), mask > 0 { snapshot.completions.masks[day] = UInt8(mask & 31) }
            }
        }
        return snapshot
    }
}
