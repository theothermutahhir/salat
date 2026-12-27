import SwiftUI

@main
@MainActor
struct SalatWatchApp: App {
    private static let state = AppState()
    private static let presenter = NotificationPresenter(state: state)

    init() {
        _ = Self.presenter
    }

    var body: some Scene {
        WindowGroup {
            WatchTodayView().environmentObject(Self.state)
                #if DEBUG
                .onAppear(perform: seedDemo)
                #endif
        }
    }

    #if DEBUG
    /// Launched with SALAT_DEMO set, shows a day without an iPhone to send it. Used for CI screenshots.
    private func seedDemo() {
        guard ProcessInfo.processInfo.environment["SALAT_DEMO"] != nil else { return }
        // The script that takes the picture picks a time zone where it is between four and five.
        let zone = TimeZone.current
        let today = Clock.civilDay(at: .now, in: zone)
        // Start and end of each prayer, in minutes after local midnight.
        let minutes = [345, 440, 765, 930, 930, 1090, 1090, 1180, 1180, 1785]
        let days = (today - 1...today + 2).map { day in
            minutes.map { Int64(day) * 86_400 + Int64($0 * 60 - zone.secondsFromGMT()) }
        }
        Self.state.save(ScheduleCache(city: "Amsterdam", zone: zone.identifier, firstDay: today - 1, days: days))
        for prayer in [Prayer.fajr, .dhuhr] { Self.state.set(.prayed, prayer, on: today) }
    }
    #endif
}

/// The Watch shows the schedule the iPhone or iPad worked out, which reaches it
/// through iCloud, and marks prayers done the same way.
struct WatchTodayView: View {
    @EnvironmentObject private var state: AppState
    @State private var selectedPrayer: Slot.ID?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let schedule = state.schedule, let moment = Moment(now: context.date, schedule: schedule) {
                list(moment, now: context.date, zone: schedule.timeZone)
            } else {
                Text("Open Salah on your iPhone to load prayer times.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
        .onOpenURL { url in
            let parts = url.pathComponents
            guard url.scheme == "salat-watch", url.host == "log", parts.count == 3,
                  let day = Int32(parts[1]), let raw = Int32(parts[2]), let prayer = Prayer(rawValue: raw),
                  let schedule = state.schedule,
                  abs(Int(day) - Int(Clock.civilDay(at: .now, in: schedule.timeZone))) <= 1,
                  let window = schedule.windows(on: day)?.first(where: { $0.prayer == prayer }),
                  let start = window.start, start <= Date(),
                  !state.log.isPaused(day), !state.log.isDone(prayer, on: day) else { return }
            selectedPrayer = Slot.ID(day: day, prayer: prayer)
        }
        .confirmationDialog(
            selectedPrayer?.prayer.name ?? "Prayer",
            isPresented: Binding(get: { selectedPrayer != nil }, set: { if !$0 { selectedPrayer = nil } }),
            titleVisibility: .visible,
            presenting: selectedPrayer
        ) { slot in
            Button("I prayed") { state.set(.prayed, slot.prayer, on: slot.day) }
            if let window = state.schedule?.windows(on: slot.day)?.first(where: { $0.prayer == slot.prayer }),
               let end = window.end, end <= Date() {
                Button("I made it up later") { state.set(.madeUp, slot.prayer, on: slot.day) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func list(_ moment: Moment, now: Date, zone: TimeZone) -> some View {
        List {
            if let slot = moment.current, let end = slot.window.end {
                let done = state.log.isDone(slot.window.prayer, on: slot.day)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Now").font(Theme.font(.caption2, weight: .semibold)).textCase(.uppercase).foregroundStyle(Theme.prayerInk(slot.window.prayer))
                    Text(slot.window.prayer.name).font(Theme.font(.title2, weight: .semibold))
                    Text("\(Clock.remaining(from: now, to: end)) left")
                        .font(Theme.font(.headline, weight: .semibold))
                        .foregroundStyle(Theme.sun)
                    Button {
                        state.set(done ? .none : .prayed, slot.window.prayer, on: slot.day)
                    } label: {
                        Label(done ? "Done" : "Prayed", systemImage: done ? "checkmark.circle.fill" : "circle")
                            .frame(maxWidth: .infinity)
                    }
                    .tint(done ? Theme.color(for: slot.window.prayer) : Theme.sun)
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(done ? Color.white : Color.black)
                    .sensoryFeedback(.success, trigger: done)
                }
                .listRowBackground(Color.clear)
            } else if let slot = moment.next, let start = slot.window.start {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Next").font(Theme.font(.caption2, weight: .semibold)).textCase(.uppercase).foregroundStyle(Theme.prayerInk(slot.window.prayer))
                    Text(slot.window.prayer.name).font(Theme.font(.title2, weight: .semibold))
                    Text("at \(Clock.time(start, in: zone))").font(Theme.font(.headline, weight: .semibold))
                }
                .listRowBackground(Color.clear)
            }
            ForEach(moment.today) { window in
                let done = state.log.isDone(window.prayer, on: moment.day)
                let upcoming = window.start.map { $0 > now } ?? true
                Button {
                    if done {
                        state.set(.none, window.prayer, on: moment.day)
                    } else if let end = window.end, end <= now {
                        selectedPrayer = Slot.ID(day: moment.day, prayer: window.prayer)
                    } else {
                        state.set(.prayed, window.prayer, on: moment.day)
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(window.prayer.name).fontWeight(window.contains(now) ? .semibold : .regular)
                            Text(window.start.map { Clock.time($0, in: zone) } ?? "—")
                                .font(Theme.font(.caption2))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(done ? Theme.prayerInk(window.prayer) : .secondary)
                    }
                }
                .disabled(upcoming && !done)
                .accessibilityValue(done ? "Done" : "Not done")
            }
        }
        .navigationTitle("\(state.log.count(on: moment.day)) of 5")
    }
}
