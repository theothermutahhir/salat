import SwiftUI
import WidgetKit

struct DayEntry: TimelineEntry {
    let date: Date
    let schedule: ScheduleCache?
    let completions: Completions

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
        let dates = first.moment?.boundaries(after: first.date) ?? []
        let entries = [first] + dates.map { entry(at: $0) }
        let zone = first.schedule?.timeZone ?? .current
        let calendar = Clock.calendar(in: zone)
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: first.date)) ?? first.date
        completion(Timeline(entries: entries, policy: .after(max(midnight, dates.last ?? midnight))))
    }

    private func entry(at date: Date) -> DayEntry {
        let stored = Storage.read(Storage.local)
        return DayEntry(date: date, schedule: stored.schedule, completions: stored.completions)
    }

    /// A made-up afternoon for the widget gallery.
    static var sample: DayEntry {
        let now = Date()
        let day = Clock.civilDay(at: now, in: .current)
        let offsets: [Double] = [-9, -7, -3, -1, -1, 1.2, 1.2, 3, 3, 8]
        let today = offsets.map { Int64(now.timeIntervalSince1970 + $0 * 3600) }
        let schedule = ScheduleCache(city: "", zone: TimeZone.current.identifier, firstDay: day, days: [today])
        return DayEntry(date: now, schedule: schedule, completions: Completions(masks: [day: 3]))
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    var body: some View {
        if let moment = entry.moment, let zone = entry.schedule?.timeZone {
            HStack(alignment: .top, spacing: 14) {
                summary(moment, zone: zone)
                if family != .systemSmall {
                    VStack(spacing: 5) {
                        ForEach(moment.today) { window in
                            let done = entry.completions.isDone(window.prayer, on: moment.day)
                            HStack {
                                Text(window.prayer.name).fontWeight(window.contains(entry.date) ? .semibold : .regular)
                                Spacer()
                                Text(window.start.map { Clock.time($0, in: zone) } ?? "—").monospacedDigit()
                                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(done ? Theme.doneInk : Theme.muted)
                            }
                            .font(.caption)
                            .foregroundStyle(window.contains(entry.date) ? Theme.ink : Theme.muted)
                        }
                    }
                }
            }
        } else {
            Text("Open Salat to choose a city.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private func summary(_ moment: Moment, zone: TimeZone) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let slot = moment.current, let end = slot.window.end {
                Text("Now").font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(Theme.doneInk)
                Text(slot.window.prayer.name).font(Theme.serif(.title2))
                Text("\(Clock.remaining(from: entry.date, to: end)) left")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.warm)
                Text("until \(Clock.time(end, in: zone))").font(.caption).foregroundStyle(Theme.muted)
            } else if let slot = moment.next, let start = slot.window.start {
                Text("Next").font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(Theme.doneInk)
                Text(slot.window.prayer.name).font(Theme.serif(.title2))
                Text("at \(Clock.time(start, in: zone))").font(.subheadline.weight(.semibold))
            }
            Spacer(minLength: 4)
            PrayerDots(mask: entry.completions.masks[moment.day] ?? 0, size: 10)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Today", provider: DayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) { Theme.paper }
        }
        .configurationDisplayName("Today's prayers")
        .description("The prayer that is open now, how long is left, and today's checkmarks.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TowerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerTower", provider: DayProvider()) { entry in
            let total = entry.completions.total
            VStack(alignment: .leading, spacing: 2) {
                Spacer()
                Text(TowerMilestone.current(for: total)?.name ?? "Prayer tower")
                    .font(Theme.serif(.headline, weight: .semibold))
                Text("\(total.formatted()) \(total == 1 ? "brick" : "bricks")")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .containerBackground(for: .widget) {
                ZStack {
                    Color(hex: 0x1f4d41)
                    if let landmark = TowerMilestone.current(for: total) { TowerPhoto(landmark: landmark) }
                    LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                }
            }
        }
        .configurationDisplayName("Prayer Tower")
        .description("The landmark your prayer tower has reached.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct SalatWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        TowerWidget()
    }
}
