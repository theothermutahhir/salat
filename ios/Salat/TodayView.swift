import SwiftUI

struct TodayView: View {
    let preferences: Preferences
    let status: NotificationScheduler.Status
    @ObservedObject var progress: PrayerProgress
    let save: (Preferences) -> Void

    @State private var showsSettings = false
    @State private var showsCityPicker = false

    private let accent = Color(red: 0.19, green: 0.40, blue: 0.32)

    var body: some View {
        NavigationStack {
            ScrollView {
                if let city = preferences.city {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        schedule(city: city, now: context.date)
                    }
                } else {
                    ContentUnavailableView {
                        Label("Prayer times for your city", systemImage: "sun.horizon")
                    } description: {
                        Text("Choose a city to see when each prayer starts and ends.")
                    } actions: {
                        Button("Choose city") { showsCityPicker = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(.top, 70)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Salat for ADHD")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .tint(accent)
        .sheet(isPresented: $showsSettings) {
            SettingsView(preferences: preferences, status: status, save: save)
                .tint(accent)
        }
        .sheet(isPresented: $showsCityPicker) {
            CityPicker { city in
                var updated = preferences
                updated.city = city
                save(updated)
            }
            .tint(accent)
        }
    }

    private func schedule(city: City, now: Date) -> some View {
        let snapshot = progress.snapshot(city: city, now: now)
        let day = PrayerCore.civilDay(at: now, city: city)
        let calendar = PrayerCore.calendar(for: city)
        let today = PrayerCore.windows(for: now, preferences: preferences, city: city)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let previous = PrayerCore.windows(for: yesterday, preferences: preferences, city: city)
        let following = PrayerCore.windows(for: tomorrow, preferences: preferences, city: city)
        let current = (previous + today).first { $0.contains(now) }
        let next = (previous + today + following).first { ($0.start ?? .distantPast) > now }

        return VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text(displayDate(now, in: city))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button {
                    showsCityPicker = true
                } label: {
                    HStack(spacing: 8) {
                        Text(city.name)
                            .font(.system(.largeTitle, design: .serif, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Change city")
            }

            if let next, let start = next.start {
                nextCard(prayer: next.prayer, date: start, city: city, now: now)
            }

            HStack {
                Text("\(snapshot.today) of 5 today")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(accent.opacity(0.10), in: Capsule())
                Spacer()
                if snapshot.streak > 0 {
                    Label("\(snapshot.streak) day streak", systemImage: "flame")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(accent.opacity(0.10), in: Capsule())
                }
            }

            VStack(spacing: 0) {
                HStack {
                    Text("Prayer").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Starts").frame(minWidth: 66, alignment: .trailing)
                    Text("Ends").frame(minWidth: 66, alignment: .trailing)
                    Spacer().frame(width: 38)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
                .padding(16)

                ForEach(today) { row in
                    Divider().padding(.horizontal, 16)
                    prayerRow(row, active: current?.id == row.id && row.contains(now),
                              done: progress.isDone(row.prayer, day: day), city: city) {
                        let time = Date()
                        guard PrayerCore.civilDay(at: time, city: city) == day else { return }
                        progress.toggle(row.prayer, day: day, city: city, now: time)
                    }
                }
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))

            TowerView(progress: snapshot)
                .padding(14)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))

            Text(preferences.method.label + " · " + preferences.asr.label + " Asr")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    private func nextCard(prayer: Prayer, date: Date, city: City, now: Date) -> some View {
        let minutes = max(1, Int(ceil(date.timeIntervalSince(now) / 60)))
        let duration = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Next prayer")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color(red: 0.77, green: 0.92, blue: 0.84))
                Spacer()
                Image(systemName: prayer.symbol)
                    .font(.title2)
                    .accessibilityHidden(true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(prayer.name)
                    Spacer(minLength: 12)
                    Text(displayTime(date, in: city))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(prayer.name)
                    Text(displayTime(date, in: city))
                }
            }
            .font(.system(.largeTitle, design: .serif, weight: .medium))
            Text("In \(duration)").font(.subheadline)
        }
        .padding(22)
        .foregroundStyle(.white)
        .background(
            TowerBackdrop(),
            in: RoundedRectangle(cornerRadius: 23)
        )
        .accessibilityElement(children: .combine)
    }

    private func prayerRow(_ row: PrayerWindow, active: Bool, done: Bool, city: City, toggle: @escaping () -> Void) -> some View {
        let start = row.start.map { displayTime($0, in: city) } ?? "—"
        let end = row.end.map { displayTime($0, in: city) } ?? "—"
        let overnight = if let first = row.start, let last = row.end {
            !PrayerCore.calendar(for: city).isDate(first, inSameDayAs: last)
        } else {
            false
        }

        return Button(action: toggle) {
            HStack {
                Label(row.prayer.name, systemImage: row.prayer.symbol)
                    .foregroundStyle(active ? accent : .primary)
                    .fontWeight(active ? .semibold : .regular)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(start).frame(minWidth: 66, alignment: .trailing)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(end)
                    if overnight { Text("Next day").font(.caption2).foregroundStyle(.secondary) }
                  }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .monospacedDigit()
        .accessibilityLabel("\(row.prayer.name)\(active ? ", current prayer" : "")")
        .accessibilityHint(done ? "Marks prayer as not done" : "Marks prayer as done")
        .accessibilityValue("\(done ? "Done. " : "")Starts \(row.start == nil ? "unavailable" : start), ends \(row.end == nil ? "unavailable" : end)\(overnight ? " next day" : "")")
    }

    private func displayTime(_ date: Date, in city: City) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = city.timeZone
        return date.formatted(style)
    }

    private func displayDate(_ date: Date, in city: City) -> String {
        var style = Date.FormatStyle().weekday(.wide).month(.wide).day()
        style.timeZone = city.timeZone
        return date.formatted(style)
    }
}
