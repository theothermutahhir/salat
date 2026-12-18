import SwiftUI
import WidgetKit

@main
struct PrayerComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerComplication", provider: DayProvider()) { entry in
            PrayerFace(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Salah")
        .description("See the current prayer and tap to log it.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

private struct PrayerFace: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    var body: some View {
        if let moment = entry.moment, let schedule = entry.schedule {
            // In a gap such as the morning after sunrise, keep Fajr available to log.
            let previous = moment.today.last { ($0.end ?? .distantFuture) <= entry.date }
            let recent = previous.map { Slot(day: moment.day, window: $0) }
            let pending: Slot? = recent.flatMap { entry.log.isDone($0.window.prayer, on: $0.day) ? nil : $0 }
            if let slot = moment.current ?? pending ?? moment.next {
                face(slot, zone: schedule.timeZone)
            } else {
                Label("Salah", systemImage: "moon.stars")
            }
        } else {
            Label("Salah", systemImage: "moon.stars")
        }
    }

    private func face(_ slot: Slot, zone: TimeZone) -> some View {
        let prayer = slot.window.prayer
        let done = entry.log.isDone(prayer, on: slot.day)
        let upcoming = (slot.window.start ?? .distantFuture) > entry.date
        let ended = (slot.window.end ?? .distantFuture) <= entry.date
        let actionable = !done && !upcoming && !entry.log.isPaused(slot.day)
        let url = URL(string: "salat-watch://log/\(slot.day)/\(prayer.rawValue)")
        let time = (upcoming ? slot.window.start : slot.window.end).map { Clock.time($0, in: zone) } ?? ""
        return VStack(alignment: family == .accessoryCircular ? .center : .leading, spacing: 1) {
            Image(systemName: done ? "checkmark.circle.fill" : prayer.symbol)
                .widgetAccentable()
            Text(prayer.name).font(.headline).lineLimit(1).minimumScaleFactor(0.5)
            if family == .accessoryRectangular {
                Text(done ? "Prayed" : upcoming ? "At \(time)" : ended ? "Ended \(time)" : "Until \(time)")
                    .font(.caption)
            }
        }
        .widgetURL(actionable ? url : nil)
    }
}
