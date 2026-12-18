import SwiftUI
import WidgetKit

struct DayEntry: TimelineEntry {
    let date: Date
    let schedule: ScheduleCache?
    let log: PrayerLog

    var moment: Moment? { schedule.flatMap { Moment(now: date, schedule: $0) } }
}

struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { Self.sample }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(context.isPreview ? Self.sample : entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let first = entry(at: .now)
        // One entry per prayer boundary, so the widget is right without the app running.
        let dates = Set((first.moment?.boundaries(after: first.date) ?? [])
            + [first.moment?.current?.window.end, first.moment?.next?.window.start]
                .compactMap { $0 }.filter { $0 > first.date }).sorted()
        let entries = [first] + dates.map { DayEntry(date: $0, schedule: first.schedule, log: first.log) }
        let zone = first.schedule?.timeZone ?? .current
        let calendar = Clock.calendar(in: zone)
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: first.date)) ?? first.date
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }

    private func entry(at date: Date) -> DayEntry {
        #if os(watchOS)
        let cloud = NSUbiquitousKeyValueStore.default
        cloud.synchronize()
        let stored = Storage.readValues(cloud.dictionaryRepresentation)
        #else
        let stored = Storage.read(Storage.local)
        #endif
        return DayEntry(date: date, schedule: stored.schedule, log: stored.log)
    }

    /// A made-up afternoon for the widget gallery.
    static var sample: DayEntry {
        let now = Date()
        let day = Clock.civilDay(at: now, in: .current)
        let offsets: [Double] = [-9, -7, -3, -1, -1, 1.2, 1.2, 3, 3, 8]
        let today = offsets.map { Int64(now.timeIntervalSince1970 + $0 * 3600) }
        let schedule = ScheduleCache(city: "", zone: TimeZone.current.identifier, firstDay: day, days: [today])
        return DayEntry(date: now, schedule: schedule, log: PrayerLog(days: [day: 5]))
    }
}
