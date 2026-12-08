import Foundation
import Combine
import WidgetKit

@MainActor
final class PrayerProgress: ObservableObject {
    @Published private var completed: [Int32: Set<Prayer>] = [:]

    private let storageKey = "salat.completedPrayers"

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([Int32: [Int32]].self, from: data) {
            completed = saved.mapValues { Set($0.compactMap(Prayer.init(rawValue:))) }
        }
    }

    func isDone(_ prayer: Prayer, day: Int32) -> Bool {
        completed[day]?.contains(prayer) ?? false
    }

    func toggle(_ prayer: Prayer, day: Int32, city: City, now: Date) {
        var prayers = completed[day] ?? []
        if prayers.remove(prayer) == nil { prayers.insert(prayer) }
        completed[day] = prayers.isEmpty ? nil : prayers
        if let data = try? JSONEncoder().encode(completed.mapValues({ $0.map(\.rawValue) })) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        publish(city: city, now: now)
    }

    func snapshot(city: City, now: Date) -> ProgressSnapshot {
        let day = PrayerCore.civilDay(at: now, city: city)
        let first = completed.keys.min() ?? day
        let counts: [UInt8] = first <= day ? (first...day).map { UInt8(completed[$0]?.count ?? 0) } : []
        let streak = counts.withUnsafeBufferPointer {
            Int(salat_streak($0.baseAddress, Int32($0.count), first, day))
        }
        let calendar = PrayerCore.calendar(for: city)
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return ProgressSnapshot(total: completed.values.reduce(0) { $0 + $1.count },
                                today: completed[day]?.count ?? 0, streak: streak,
                                nextMidnight: midnight)
    }

    func publish(city: City, now: Date = .now) {
        guard let shared = UserDefaults(suiteName: ProgressSnapshot.group),
              let data = try? JSONEncoder().encode(snapshot(city: city, now: now)),
              shared.data(forKey: ProgressSnapshot.key) != data else { return }
        shared.set(data, forKey: ProgressSnapshot.key)
        WidgetCenter.shared.reloadTimelines(ofKind: ProgressSnapshot.widgetKind)
    }
}
