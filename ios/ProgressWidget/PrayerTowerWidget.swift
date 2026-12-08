import SwiftUI
import WidgetKit

struct TowerEntry: TimelineEntry {
    let date: Date
    let progress: ProgressSnapshot
}

struct TowerProvider: TimelineProvider {
    func placeholder(in context: Context) -> TowerEntry {
        TowerEntry(date: .now, progress: .init(total: 14, today: 4, streak: 2, nextMidnight: .distantFuture))
    }

    func getSnapshot(in context: Context, completion: @escaping (TowerEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TowerEntry>) -> Void) {
        let entry = current()
        let midnight = entry.progress.nextMidnight
        let entries = midnight > entry.date
            ? [entry, TowerEntry(date: midnight, progress: entry.progress.at(midnight))]
            : [entry]
        completion(Timeline(entries: entries, policy: .never))
    }

    private func current() -> TowerEntry {
        let now = Date()
        let shared = UserDefaults(suiteName: ProgressSnapshot.group)
        let data = shared?.data(forKey: ProgressSnapshot.key)
        let stored = data.flatMap { try? JSONDecoder().decode(ProgressSnapshot.self, from: $0) } ?? .empty
        return TowerEntry(date: now, progress: stored.at(now))
    }
}

@main
struct PrayerTowerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: ProgressSnapshot.widgetKind, provider: TowerProvider()) { entry in
            VStack(alignment: .leading, spacing: 8) {
                TowerView(progress: entry.progress, compact: true)
                Text("\(entry.progress.today) of 5 today")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .containerBackground(for: .widget) { Color(uiColor: .secondarySystemGroupedBackground) }
        }
        .configurationDisplayName("Prayer Tower")
        .description("See today's checkmarks and watch your prayer tower grow.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
