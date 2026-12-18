import SwiftUI

@main
struct SalatWatchApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            WatchTodayView().environmentObject(state)
        }
    }
}

/// The Watch shows the schedule the iPhone or iPad worked out, which reaches it
/// through iCloud, and marks prayers done the same way.
struct WatchTodayView: View {
    @EnvironmentObject private var state: AppState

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
                    state.set(done ? .none : (window.end.map { $0 <= now } ?? false) ? .madeUp : .prayed, window.prayer, on: moment.day)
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
