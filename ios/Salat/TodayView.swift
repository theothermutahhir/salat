import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var circles: CircleStore
    @EnvironmentObject private var location: LocationWatcher
    @Environment(\.horizontalSizeClass) private var sizeClass
    let status: NotificationScheduler.Status
    let save: (Preferences) -> Void

    @State private var showsSettings = false
    @State private var showsCityPicker = false
    @State private var showsCircle = false
    @State private var showsQaza = false
    @State private var showsLocationNotice = false
    @State private var showsPause = false
    @AppStorage("introSeen") private var introSeen = false
    @AppStorage(QiblaStyle.key) private var qibla = QiblaStyle.edge.rawValue
    /// Set when launched for screenshots; names the screen to show.
    private static let demo = ProcessInfo.processInfo.environment["SALAT_DEMO"]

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
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if state.preferences.city != nil {
                        Button("Pause", systemImage: "pause.circle") { showsPause = true }
                    }
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                }
            }
            .toolbarBackground(Theme.paper, for: .navigationBar)
        }
        .tint(Theme.primary)
        .sheet(isPresented: $showsSettings) {
            SettingsView(preferences: state.preferences, name: state.name, status: status, here: location.here) { preferences, name in
                state.save(name: name)
                save(preferences)
            }
            .tint(Theme.primary)
        }
        .sheet(isPresented: $showsCityPicker) {
            CityPicker(here: location.here) { city in
                var updated = state.preferences
                updated.city = city
                save(updated)
            }
            .tint(Theme.primary)
        }
        .fullScreenCover(isPresented: Binding(get: { Self.demo == nil ? !introSeen : Self.demo == "intro" },
                                              set: { if !$0 { introSeen = true } })) {
            IntroView(hasCity: state.preferences.city != nil && Self.demo != "intro", reminding: state.preferences.starts && state.preferences.ends) { city, reminds in
                var updated = state.preferences
                if let city { updated.city = city }
                if reminds {
                    // Both reminders: when a prayer starts, and before it ends.
                    updated.starts = true
                    if !updated.ends {
                        updated.ends = true
                        updated.endLead = 20
                    }
                }
                // Saving also asks this device for permission to notify, when reminders are wanted.
                if updated.city != nil { save(updated) }
                introSeen = true
            }
            .environmentObject(location)
            .tint(Theme.primary)
        }
        .sheet(isPresented: $showsCircle) {
            CircleSheet().tint(Theme.primary)
        }
    }

    @ViewBuilder
    private func content(city: City, now: Date) -> some View {
        let schedule = PrayerCore.cache(now: now, preferences: state.preferences, city: city)
        if let moment = Moment(now: now, schedule: schedule) {
            let log = state.log
            let standing = Standing(log: log, since: state.since, moment: moment)
            let main = VStack(alignment: .leading, spacing: 16) {
                header(city: city, now: now, moment: moment)
                if showsLocationNotice, let place = location.elsewhere { locationNotice(place, city: city) }
                if let pause = log.pause(on: moment.day) { pauseNotice(pause, today: moment.day, city: city) }
                NowCard(moment: moment, now: now, zone: city.timeZone, paused: log.isPaused(moment.day),
                        isDone: { log.isDone($0.window.prayer, on: $0.day) },
                        toggle: { toggle($0.window, on: $0.day, now: now) })
                // Tahajjud sits above Fajr, where it falls in the night.
                let night = state.preferences.tahajjud ? Tahajjud(now: now, schedule: schedule, night: state.preferences.night) : nil
                DayTimeline(windows: moment.today, now: now, zone: city.timeZone,
                            mark: { log.mark($0, on: moment.day) },
                            set: { state.set($1, $0.prayer, on: moment.day) },
                            lead: night.map { AnyView(tahajjudRow($0, now: now, zone: city.timeZone)) },
                            leadSpan: night.map { $0.end.timeIntervalSince($0.start) } ?? 0)
            }
            let side = VStack(alignment: .leading, spacing: 16) {
                ConsistencyCard(log: log, standing: standing, since: state.since, latestStarted: moment.latestStarted,
                                lastEnded: moment.lastEnded)
                if !standing.missed.isEmpty { QazaCard(missed: standing.missed) { showsQaza = true } }
                FamilyCard(today: moment.day, mine: log.mask(on: moment.day), run: standing.run) { showsCircle = true }
                Text(state.preferences.method.label + " · " + state.preferences.asr.label + " Asr")
                    .font(Theme.font(.footnote))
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
                    // The day and the record of past days are separate things, so they sit well apart.
                    VStack(alignment: .leading, spacing: 44) {
                        main
                        side
                    }
                    .padding(20)
                }
            }
            .frame(maxWidth: .infinity)
            .sheet(isPresented: $showsPause) {
                PauseSheet(current: log.pause(on: moment.day), today: moment.day, zone: city.timeZone,
                           pause: { state.pause(days: $0, from: moment.day) },
                           resume: { state.resume(on: moment.day) })
                    .tint(Theme.primary)
            }
            .onAppear { if Self.demo == "missed" { showsQaza = true } }
            .sheet(isPresented: $showsQaza) {
                QazaSheet(lastEnded: moment.lastEnded, zone: city.timeZone).tint(Theme.primary)
            }
        }
    }

    /// Inside its window a prayer is marked prayed; after it has closed, made up.
    private func toggle(_ window: PrayerWindow, on day: Int32, now: Date) {
        if state.log.isDone(window.prayer, on: day) {
            state.set(.none, window.prayer, on: day)
        } else {
            let late = window.end.map { $0 <= now } ?? false
            state.set(late ? .madeUp : .prayed, window.prayer, on: day)
        }
    }

    private func header(city: City, now: Date, moment: Moment) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Text("Today").font(Theme.font(.largeTitle, weight: .semibold))
                Spacer()
                Text(city.name).font(Theme.font(.subheadline, weight: .medium))
                if location.elsewhere != nil {
                    Button {
                        withAnimation { showsLocationNotice.toggle() }
                    } label: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.accent)
                    }
                    .accessibilityLabel("You may be in another city")
                }
                if qibla != QiblaStyle.off.rawValue { QiblaCompass(city: city) }
            }
            Text("\(displayDate(now, in: city)) · \(state.log.count(on: moment.day)) of 5 prayed")
                .font(Theme.font(.subheadline))
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.ink)
    }

    private func pauseNotice(_ pause: Pause, today: Int32, city: City) -> some View {
        var style = Date.FormatStyle().weekday(.wide).day().month(.abbreviated)
        style.timeZone = city.timeZone
        let last = Date.now.addingTimeInterval(Double(pause.until - today) * 86_400).formatted(style)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Paused", systemImage: "pause.circle.fill").font(Theme.font(.subheadline, weight: .semibold))
                Text("Until \(last). Nothing counts as missed.").font(Theme.font(.footnote)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            Button("Change") { showsPause = true }
                .font(Theme.font(.footnote, weight: .semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
        .padding(14)
        .foregroundStyle(Theme.ink)
        .background(Theme.idle, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// An extra, kept apart from the five prayers: it can be ticked but never missed.
    private func tahajjudRow(_ night: Tahajjud, now: Date, zone: TimeZone) -> some View {
        let prayed = state.tahajjud.contains(night.day)
        let open = night.start <= now
        let month = state.tahajjud.filter { night.day - $0 < 30 }.count
        return Button {
            state.setTahajjud(!prayed, on: night.day)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "moon.stars").font(Theme.font(.subheadline)).frame(width: 22).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(open && now < night.end ? "Tahajjud · now" : "Tahajjud").font(Theme.font(.body, weight: .semibold))
                    Text("\(Clock.time(night.start, in: zone)) – \(Clock.time(night.end, in: zone))\(month > 0 ? " · \(month) in the last 30 nights" : "")")
                        .font(Theme.font(.subheadline, weight: .medium))
                        .monospacedDigit()
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Image(systemName: prayed ? "checkmark.circle.fill" : "circle")
                    .font(Theme.font(.title2))
                    .opacity(open || prayed ? 1 : 0.35)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .padding(.leading, 46)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(prayed ? Theme.doneInk : Theme.idleInk)
            .background(alignment: .trailing) {
                // Filled with the paper so the hour lines pass behind it.
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.paper).padding(.leading, 46)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(prayed ? Theme.doneInk.opacity(0.5) : Theme.muted.opacity(0.4), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                    .padding(.leading, 46)
            }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(open || prayed)
        .accessibilityLabel("Tahajjud, \(Clock.time(night.start, in: zone)) to \(Clock.time(night.end, in: zone))")
        .accessibilityValue(prayed ? "Prayed" : "")
    }

    private func locationNotice(_ place: City, city: City) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("You seem to be in \(place.name)").font(Theme.font(.subheadline, weight: .semibold))
                Text("Times shown are for \(city.name).").font(Theme.font(.footnote)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            Button("Update location") {
                showsLocationNotice = false
                showsSettings = true
            }
            .font(Theme.font(.footnote, weight: .semibold))
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Theme.accent)
        }
        .padding(14)
        .foregroundStyle(Theme.ink)
        .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
    var paused = false
    let isDone: (Slot) -> Bool
    let toggle: (Slot) -> Void

    var body: some View {
        // Once the open prayer is marked, the card looks ahead to the next one.
        let prayed = moment.current.flatMap { isDone($0) && moment.next != nil ? $0 : nil }
        let subject = prayed == nil ? (moment.current ?? moment.next) : moment.next
        VStack(alignment: .leading, spacing: 8) {
            if prayed == nil, let slot = moment.current, let start = slot.window.start, let end = slot.window.end {
                let done = isDone(slot)
                eyebrow(paused ? "Now · paused" : slot.day < moment.day ? "Now · from last night" : "Now")
                Text(slot.window.prayer.name).font(Theme.font(.largeTitle, weight: .semibold))
                Text("\(Clock.remaining(from: now, to: end)) left · until \(Clock.time(end, in: zone))")
                    .font(Theme.font(.headline, weight: .medium))
                    .monospacedDigit()
                ProgressView(value: min(1, max(0, now.timeIntervalSince(start) / end.timeIntervalSince(start))))
                    .tint(Theme.sun)
                    .accessibilityLabel("Time used in this prayer window")
                Button {
                    toggle(slot)
                } label: {
                    Label(done ? "\(slot.window.prayer.name) prayed" : "I prayed \(slot.window.prayer.name)",
                          systemImage: done ? "checkmark.circle.fill" : "circle")
                        .font(Theme.font(.headline, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(done ? Color.white : Theme.onSun)
                        .background(done ? Color.white.opacity(0.2) : slot.window.prayer == .dhuhr ? Color(hex: 0xfffaf0) : Theme.sun,
                                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: done)
                .accessibilityHint(done ? "Marks it not prayed" : "Marks it prayed")
                .padding(.top, 6)
            } else if let slot = moment.next, let start = slot.window.start {
                eyebrow("Next")
                Text(slot.window.prayer.name).font(Theme.font(.largeTitle, weight: .semibold))
                Text("in \(Clock.remaining(from: now, to: start)) · at \(Clock.time(start, in: zone))")
                    .font(Theme.font(.headline, weight: .medium))
                    .monospacedDigit()
                if let prayed {
                    Label("\(prayed.window.prayer.name) prayed", systemImage: "checkmark.circle.fill")
                        .font(Theme.font(.subheadline, weight: .medium))
                        .opacity(0.9)
                        .padding(.top, 4)
                }
            } else {
                Text("No prayer times for this calculation today.").font(Theme.font(.headline, weight: .semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .foregroundStyle(.white)
        .background {
            let prayer = subject?.window.prayer ?? .isha
            PatternBackground(style: .of(prayer, day: moment.day), color: Theme.color(for: prayer))
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(.footnote, weight: .semibold))
            .textCase(.uppercase)
            .kerning(1)
            .opacity(0.85)
    }
}
