import SwiftUI
import WidgetKit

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
                            let done = entry.log.isDone(window.prayer, on: moment.day)
                            HStack {
                                Text(window.prayer.name).fontWeight(window.contains(entry.date) ? .semibold : .regular)
                                Spacer()
                                Text(window.start.map { Clock.time($0, in: zone) } ?? "—").monospacedDigit()
                                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(done ? Theme.sun : .white.opacity(0.6))
                            }
                            .font(Theme.font(.caption))
                            .foregroundStyle(.white.opacity(window.contains(entry.date) ? 1 : 0.75))
                        }
                    }
                }
            }
        } else {
            Text("Open the app to choose a city.")
                .font(Theme.font(.footnote))
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    private func summary(_ moment: Moment, zone: TimeZone) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let slot = moment.current, let end = slot.window.end {
                Text("Now").font(Theme.font(.caption2, weight: .semibold)).textCase(.uppercase).foregroundStyle(.white.opacity(0.85))
                Text(slot.window.prayer.name).font(Theme.font(.title2, weight: .semibold))
                Text("\(Clock.remaining(from: entry.date, to: end)) left")
                    .font(Theme.font(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.sun)
                Text("until \(Clock.time(end, in: zone))").font(Theme.font(.caption)).foregroundStyle(.white.opacity(0.75))
            } else if let slot = moment.next, let start = slot.window.start {
                Text("Next").font(Theme.font(.caption2, weight: .semibold)).textCase(.uppercase).foregroundStyle(.white.opacity(0.85))
                Text(slot.window.prayer.name).font(Theme.font(.title2, weight: .semibold))
                Text("at \(Clock.time(start, in: zone))").font(Theme.font(.subheadline, weight: .semibold))
            }
            Spacer(minLength: 4)
            PrayerDots(mask: entry.log.mask(on: moment.day), size: 10)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Today", provider: DayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    if let moment = entry.moment, let prayer = (moment.current ?? moment.next)?.window.prayer {
                        PatternBackground(style: .of(prayer, day: moment.day), color: Theme.color(for: prayer), strength: 0.2)
                    } else {
                        Theme.primary
                    }
                }
        }
        .configurationDisplayName("Today's prayers")
        .description("The prayer that is open now, how long is left, and today's checkmarks.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct SalatWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
    }
}
