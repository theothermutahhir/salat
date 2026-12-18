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
    @Published private(set) var log = PrayerLog()
    /// The first day the app was used. Nothing before it counts as missed.
    @Published private(set) var since: Int32 = 0
    @Published private(set) var schedule: ScheduleCache?
    /// The nights tahajjud was prayed, named by the day of the Fajr they ended at.
    @Published private(set) var tahajjud: Set<Int32> = []
    @Published private(set) var name = ""

    /// A stable random id for this person in a circle. Not tied to their Apple account.
    private(set) var memberID = ""

    private let local = Storage.local
    private let cloud = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?

    init() {
        #if os(watchOS)
        // Keep the existing Watch cache when moving to the complication’s App Group.
        if !local.bool(forKey: "watchCacheMigrated") {
            for (key, value) in UserDefaults.standard.dictionaryRepresentation() where Storage.synced(key) {
                if local.object(forKey: key) == nil { local.set(value, forKey: key) }
            }
            local.set(true, forKey: "watchCacheMigrated")
        }
        #endif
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

    func save(name value: String) {
        name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        write(Storage.nameKey, name)
    }

    func save(_ value: ScheduleCache) {
        guard value != schedule else { return }
        schedule = value
        if let data = try? JSONEncoder().encode(value) { write(Storage.scheduleKey, data) }
    }

    func save(_ value: Preferences) {
        if since == 0, let city = value.city {
            since = Clock.civilDay(at: .now, in: city.timeZone)
            write(Storage.sinceKey, Int(since))
        }
        preferences = value
        if let data = try? JSONEncoder().encode(value) { write(Storage.preferencesKey, data) }
    }

    func set(_ mark: Mark, _ prayer: Prayer, on day: Int32) {
        log.set(mark, prayer, on: day)
        store(buckets: [Storage.bucket(day)])
    }

    /// Records every listed prayer the same way, for clearing days in bulk.
    func set(_ mark: Mark, for slots: [Slot.ID]) {
        for slot in slots { log.set(mark, slot.prayer, on: slot.day) }
        store(buckets: Set(slots.map { Storage.bucket($0.day) }))
    }

    func setTahajjud(_ prayed: Bool, on day: Int32) {
        if prayed { tahajjud.insert(day) } else { tahajjud.remove(day) }
        if let data = try? JSONEncoder().encode(tahajjud.sorted()) { write(Storage.tahajjudKey, data) }
    }

    /// Pauses for a number of days counted from today, today included.
    func pause(days: Int, from today: Int32) {
        // Changing a running pause keeps the day it began.
        let from = log.pause(on: today)?.from ?? today
        var pauses = log.pauses.filter { $0.until < today }
        pauses.append(Pause(from: from, until: today + Int32(max(1, days)) - 1))
        store(pauses)
    }

    /// Ends the pause covering today. Days already passed stay paused.
    func resume(on today: Int32) {
        store(log.pauses.compactMap { pause in
            guard pause.contains(today) else { return pause }
            return pause.from < today ? Pause(from: pause.from, until: today - 1) : nil
        })
    }

    private func store(_ pauses: [Pause]) {
        log.pauses = pauses
        if let data = try? JSONEncoder().encode(pauses) { write(Storage.pausesKey, data) }
    }

    #if DEBUG
    /// For demo data only: pretend the app has been in use since an earlier day.
    func backdate(since day: Int32) {
        since = day
        write(Storage.sinceKey, Int(day))
    }
    #endif

    private func store(buckets: Set<Int32>) {
        for bucket in buckets {
            write(Storage.logKey(bucket), Storage.encode(log.days.filter { Storage.bucket($0.key) == bucket }))
        }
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
        log = snapshot.log
        since = Int32(local.integer(forKey: Storage.sinceKey))
        tahajjud = Set(local.data(forKey: Storage.tahajjudKey).flatMap { try? JSONDecoder().decode([Int32].self, from: $0) } ?? [])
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
        #if canImport(WidgetKit)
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
    static let sinceKey = "since"
    static let pausesKey = "pauses"
    static let tahajjudKey = "tahajjud"

    struct Snapshot {
        var preferences = Preferences()
        var log = PrayerLog()
        var schedule: ScheduleCache?
    }

    /// The App Group named in Info.plist, or the app's own defaults without one.
    static var local: UserDefaults {
        let group = Bundle.main.object(forInfoDictionaryKey: "SalatAppGroup") as? String
        return group.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    /// The log is stored in 32-day buckets so one change rewrites little.
    static func bucket(_ day: Int32) -> Int32 { day >> 5 }
    static func logKey(_ bucket: Int32) -> String { "log.\(bucket)" }
    static func synced(_ key: String) -> Bool {
        key.hasPrefix("log.") || [preferencesKey, scheduleKey, nameKey, memberKey, sinceKey, pausesKey, tahajjudKey].contains(key)
    }

    static func encode(_ days: [Int32: UInt16]) -> Data {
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
        if let data = defaults.data(forKey: pausesKey) {
            snapshot.log.pauses = (try? JSONDecoder().decode([Pause].self, from: data)) ?? []
        }
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix("log.") {
            guard let data = value as? Data,
                  let days = try? JSONDecoder().decode([String: Int].self, from: data) else { continue }
            for (day, mask) in days {
                if let day = Int32(day), mask > 0 { snapshot.log.days[day] = UInt16(mask & 1023) }
            }
        }
        return snapshot
    }
}
