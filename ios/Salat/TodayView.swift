import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var circles: CircleStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    let status: NotificationScheduler.Status
    let save: (Preferences) -> Void
    let toggle: (Prayer, Int32) -> Void

    @State private var showsSettings = false
    @State private var showsCityPicker = false
    @State private var showsCircle = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let city = state.preferences.city {
                    TimelineView(.periodic(from: .now, by: 20)) { context in
                        content(city: city, now: context.date)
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
            .background(Theme.paper)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                }
            }
            .toolbarBackground(Theme.paper, for: .navigationBar)
        }
        .tint(Theme.now)
        .sheet(isPresented: $showsSettings) {
            SettingsView(preferences: state.preferences, name: state.name, status: status) { preferences, name in
                state.save(name: name)
                save(preferences)
            }
            .tint(Theme.now)
        }
        .sheet(isPresented: $showsCityPicker) {
            CityPicker { city in
                var updated = state.preferences
                updated.city = city
                save(updated)
            }
            .tint(Theme.now)
        }
        .sheet(isPresented: $showsCircle) {
            CircleSheet().tint(Theme.now)
        }
    }

    @ViewBuilder
    private func content(city: City, now: Date) -> some View {
        let schedule = PrayerCore.cache(now: now, preferences: state.preferences, city: city)
        if let moment = Moment(now: now, schedule: schedule) {
            let done = state.completions
            let main = VStack(alignment: .leading, spacing: 18) {
                header(city: city, now: now, moment: moment)
                NowCard(moment: moment, now: now, zone: city.timeZone,
                        isDone: { done.isDone($0.window.prayer, on: $0.day) },
                        toggle: { toggle($0.window.prayer, $0.day) })
                DayTimeline(windows: moment.today, now: now, zone: city.timeZone,
                            isDone: { done.isDone($0, on: moment.day) },
                            toggle: { toggle($0, moment.day) })
            }
            let side = VStack(alignment: .leading, spacing: 18) {
                FamilyCard(today: moment.day, mine: done.masks[moment.day] ?? 0,
                           streak: done.streak(today: moment.day)) { showsCircle = true }
                if let ayah = Ayah.of(day: moment.day) { AyahCard(ayah: ayah) }
                TowerCard(total: done.total)
                Text(state.preferences.method.label + " · " + state.preferences.asr.label + " Asr")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            Group {
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: 28) {
                        main.frame(maxWidth: 520)
                        side.frame(maxWidth: 420)
                    }
                    .padding(28)
                } else {
                    VStack(alignment: .leading, spacing: 18) {
                        main
                        side
                    }
                    .padding(20)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func header(city: City, now: Date, moment: Moment) -> some View {
        let count = state.completions.count(on: moment.day)
        let streak = state.completions.streak(today: moment.day)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today").font(Theme.serif(.largeTitle))
                Spacer()
                Button {
                    showsCityPicker = true
                } label: {
                    HStack(spacing: 4) {
                        Text(city.name)
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                    }
                    .font(.subheadline)
                }
                .accessibilityHint("Change city")
            }
            HStack(spacing: 6) {
                Text(displayDate(now, in: city))
                Text("·")
                Text("\(count) of 5 done")
                if streak > 0 {
                    Text("·")
                    Label("\(streak) day streak", systemImage: "flame.fill")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(Theme.warm)
                }
            }
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .foregroundStyle(Theme.ink)
    }

    private func displayDate(_ date: Date, in city: City) -> String {
        var style = Date.FormatStyle().weekday(.abbreviated).month(.abbreviated).day()
        style.timeZone = city.timeZone
        return date.formatted(style)
    }
}

/// The one thing to do now: the open prayer, how long is left, and one button.
struct NowCard: View {
    let moment: Moment
    let now: Date
    let zone: TimeZone
    let isDone: (Slot) -> Bool
    let toggle: (Slot) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let slot = moment.current, let start = slot.window.start, let end = slot.window.end {
                let done = isDone(slot)
                Text(slot.day < moment.day ? "Now · from last night" : "Now")
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .opacity(0.8)
                Text(slot.window.prayer.name).font(Theme.serif(.largeTitle))
                Text("\(Clock.remaining(from: now, to: end)) left · until \(Clock.time(end, in: zone))")
                    .font(.headline)
                    .monospacedDigit()
                ProgressView(value: min(1, max(0, now.timeIntervalSince(start) / end.timeIntervalSince(start))))
                    .tint(Theme.sun)
                    .accessibilityLabel("Time used in this prayer window")
                Button {
                    toggle(slot)
                } label: {
                    Label(done ? "\(slot.window.prayer.name) done" : "I prayed \(slot.window.prayer.name)",
                          systemImage: done ? "checkmark.circle.fill" : "circle")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(done ? Color.white : Color(hex: 0x1b2a26))
                        .background(done ? Color.white.opacity(0.18) : Theme.sun,
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: done)
                .accessibilityHint(done ? "Marks it not done" : "Marks it done")
                .padding(.top, 4)
            } else if let slot = moment.next, let start = slot.window.start {
                Text("Next")
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .opacity(0.8)
                Text(slot.window.prayer.name).font(Theme.serif(.largeTitle))
                Text("at \(Clock.time(start, in: zone)) · in \(Clock.remaining(from: now, to: start))")
                    .font(.headline)
                    .monospacedDigit()
            } else {
                Text("No prayer times for this calculation today.").font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .foregroundStyle(.white)
        .background(Color(hex: 0x1f4d41), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
