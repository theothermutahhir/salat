import SwiftUI

/// What the consistency card and the circles show: forgiving numbers that
/// recover quickly after a miss, instead of one streak that drops to zero.
struct Standing {
    let today: Int32
    let weekDone: Int
    let weekDue: Int
    /// Prayers in a row, up to now.
    let run: Int
    let steadiest: Prayer?
    let missed: [Slot.ID]

    init(log: PrayerLog, since: Int32, moment: Moment) {
        today = moment.day
        let week = log.week(today: moment.day, since: since, latestStarted: moment.latestStarted)
        weekDone = week.done
        weekDue = week.due
        run = log.run(lastEnded: moment.lastEnded, latestStarted: moment.latestStarted)
        steadiest = log.steadiest(today: moment.day)
        missed = since > 0 ? log.missed(since: since, lastEnded: moment.lastEnded) : []
    }
}

/// Four weeks as a wall of tiles, one per prayer. Praying fills a tile, a
/// missed prayer stays an outline, and making it up fills it in gold.
struct ConsistencyCard: View {
    let log: PrayerLog
    let standing: Standing
    let since: Int32
    let latestStarted: Int
    let lastEnded: Int

    private let days = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your last four weeks").font(Theme.font(.headline, weight: .semibold))
                Spacer()
                Text("one tile per prayer").font(Theme.font(.caption)).foregroundStyle(Theme.muted)
            }
            wall
            HStack(spacing: 14) {
                key("Prayed", Theme.primary, filled: true)
                key("Made up", Theme.sun, filled: true)
                key("Missed", Theme.accent, filled: false)
                if ((standing.today - Int32(days - 1))...standing.today).contains(where: log.isPaused) {
                    Text("– Paused").font(Theme.font(.caption)).foregroundStyle(Theme.muted)
                }
            }
            HStack(spacing: 8) {
                stat("\(standing.weekDone)/\(standing.weekDue)", "this week")
                stat("\(standing.run)", standing.run == 1 ? "prayer in a row" : "prayers in a row")
                stat(standing.steadiest?.name ?? "–", "your steadiest")
            }
        }
        .card()
    }

    /// Plain tiles in four blocks of a week, so the eye can count them.
    private var wall: some View {
        let gap: CGFloat = 8
        return GeometryReader { proxy in
            let tile = (proxy.size.width - gap * 3) / CGFloat(days)
            Canvas { context, _ in
                for column in 0..<days {
                    let day = standing.today - Int32(days - 1 - column)
                    let x = tile * CGFloat(column) + gap * CGFloat(column / 7)
                    // On a complete day the five tiles turn into stars.
                    let complete = log.count(on: day) == 5
                    let paused = log.isPaused(day)
                    for prayer in Prayer.allCases {
                        let box = CGRect(x: x, y: tile * CGFloat(prayer.rawValue), width: tile, height: tile).insetBy(dx: 1.6, dy: 1.6)
                        let shape = complete
                            ? StarGeometry.star(center: CGPoint(x: box.midX, y: box.midY), apothem: tile / 2 - 0.3, sides: 8,
                                                rotation: .pi / 8, angle: 62 * .pi / 180)
                            : Path(roundedRect: box, cornerRadius: box.width * 0.22)
                        let position = PrayerLog.position(prayer, on: day)
                        switch log.mark(prayer, on: day) {
                        case .prayed, .cleared: context.fill(shape, with: .color(Theme.primary))
                        case .madeUp: context.fill(shape, with: .color(Theme.sun))
                        case .none: break
                        }
                        if log.mark(prayer, on: day) == .none {
                            // Missed once its window has closed; otherwise not due yet, or before first use.
                            if paused {
                                // A short dash: nothing was expected.
                                let dash = CGRect(x: box.minX + box.width * 0.2, y: box.midY - 1, width: box.width * 0.6, height: 2)
                                context.fill(Path(roundedRect: dash, cornerRadius: 1), with: .color(Theme.muted.opacity(0.55)))
                            } else if day >= since, position < latestStarted || (position == latestStarted && position <= lastEnded) {
                                context.stroke(shape, with: .color(Theme.accent), lineWidth: 1.4)
                            } else {
                                context.fill(shape, with: .color(Theme.ink.opacity(0.08)))
                            }
                        }
                    }
                }
            }
        }
        .aspectRatio(CGFloat(days) / 5 * 1.04, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Prayers over the last four weeks")
        .accessibilityValue("\(standing.weekDone) of \(standing.weekDue) this week, \(standing.missed.count) to make up")
    }

    private func key(_ label: String, _ color: Color, filled: Bool) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3)
                .fill(filled ? color : .clear)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(color, lineWidth: 1.5))
                .frame(width: 10, height: 10)
            Text(label)
        }
        .font(Theme.font(.caption))
        .foregroundStyle(Theme.muted)
        .accessibilityHidden(true)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(Theme.font(.title3, weight: .semibold)).monospacedDigit()
            Text(label).font(Theme.font(.caption)).foregroundStyle(Theme.muted)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.idle.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// How many prayers are waiting to be made up, and the way in to do it.
struct QazaCard: View {
    let missed: [Slot.ID]
    let open: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(missed.count == 1 ? "1 prayer to make up" : "\(missed.count) prayers to make up")
                    .font(Theme.font(.headline, weight: .semibold))
                Text(Self.breakdown(missed)).font(Theme.font(.footnote)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Button("Qaza", action: open)
                .font(Theme.font(.subheadline, weight: .semibold))
                // The card's ink would otherwise colour the label.
                .foregroundStyle(.white)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
        }
        .card()
    }

    static func breakdown(_ missed: [Slot.ID]) -> String {
        Prayer.allCases.compactMap { prayer in
            let count = missed.filter { $0.prayer == prayer }.count
            return count > 0 ? "\(count) \(prayer.name)" : nil
        }
        .joined(separator: " · ")
    }
}

/// Missed prayers, to make up one at a time or to clear when they were
/// prayed but never logged.
struct QazaSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let lastEnded: Int
    let zone: TimeZone

    private var missed: [Slot.ID] {
        state.since > 0 ? state.log.missed(since: state.since, lastEnded: lastEnded) : []
    }

    var body: some View {
        let missed = missed
        NavigationStack {
            List {
                if missed.isEmpty {
                    ContentUnavailableView("Nothing to make up", systemImage: "checkmark.seal",
                                           description: Text("Prayers you miss will be kept here until you make them up."))
                } else {
                    Section {
                        ForEach(Prayer.allCases) { prayer in
                            let mine = missed.filter { $0.prayer == prayer }
                            if let oldest = mine.first {
                                HStack {
                                    Label(prayer.name, systemImage: prayer.symbol)
                                    Spacer()
                                    Text("\(mine.count)").monospacedDigit().foregroundStyle(.secondary)
                                    Button("Made up one") { state.set(.madeUp, prayer, on: oldest.day) }
                                        .buttonStyle(.bordered)
                                        .buttonBorderShape(.capsule)
                                }
                            }
                        }
                    } header: {
                        Text("To make up")
                    } footer: {
                        Text("Made up one marks the oldest missed prayer of that kind as qaza.")
                    }
                    ForEach(months(missed), id: \.title) { month in
                        Section {
                            ForEach(month.days, id: \.day) { entry in
                                dayRow(entry.day, prayers: entry.prayers, all: missed)
                            }
                        } header: {
                            HStack {
                                Text(month.title)
                                Spacer()
                                Button("I prayed these") { clear(month.days.flatMap { day in day.prayers.map { Slot.ID(day: day.day, prayer: $0) } }) }
                                    .font(Theme.font(.caption))
                                    .textCase(nil)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Missed prayers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) }
            }
        }
    }

    private func dayRow(_ day: Int32, prayers: [Prayer], all: [Slot.ID]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title(day)).font(Theme.font(.subheadline, weight: .medium))
                Spacer()
                Menu {
                    Button("I prayed this day") { clear(prayers.map { Slot.ID(day: day, prayer: $0) }) }
                    Button("I prayed this whole week") { clear(all.filter { week($0.day) == week(day) }) }
                } label: {
                    Image(systemName: "ellipsis.circle").accessibilityLabel("Clear options")
                }
            }
            HStack(spacing: 6) {
                ForEach(prayers) { prayer in
                    Menu(prayer.name) {
                        Button("I made it up", systemImage: "arrow.uturn.backward.circle") { state.set(.madeUp, prayer, on: day) }
                        Button("I prayed it on time", systemImage: "checkmark.circle") { state.set(.prayed, prayer, on: day) }
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }
            }
        }
        .padding(.vertical, 2)
    }

    /// Clearing records the prayers as prayed without calling them qaza.
    private func clear(_ slots: [Slot.ID]) {
        state.set(.cleared, for: slots)
    }

    private func date(_ day: Int32) -> Date {
        // Noon, so the civil date is the same in every time zone that matters here.
        Date(timeIntervalSince1970: Double(day) * 86_400 + 43_200 - Double(zone.secondsFromGMT()))
    }

    private func title(_ day: Int32) -> String {
        var style = Date.FormatStyle().weekday(.wide).day().month(.abbreviated)
        style.timeZone = zone
        return date(day).formatted(style)
    }

    private func week(_ day: Int32) -> Int {
        let calendar = Clock.calendar(in: zone)
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date(day))
        return (parts.yearForWeekOfYear ?? 0) * 100 + (parts.weekOfYear ?? 0)
    }

    private struct Month {
        let title: String
        var days: [(day: Int32, prayers: [Prayer])]
    }

    /// Newest month first, newest day first.
    private func months(_ missed: [Slot.ID]) -> [Month] {
        var style = Date.FormatStyle().month(.wide).year()
        style.timeZone = zone
        var result: [Month] = []
        let byDay = Dictionary(grouping: missed, by: \.day)
        for day in byDay.keys.sorted(by: >) {
            let title = date(day).formatted(style)
            let entry = (day: day, prayers: byDay[day, default: []].map(\.prayer).sorted { $0.rawValue < $1.rawValue })
            if result.last?.title == title { result[result.count - 1].days.append(entry) } else { result.append(Month(title: title, days: [entry])) }
        }
        return result
    }
}

/// Starts a pause, or changes or ends the one that is running.
struct PauseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var days: Int
    let current: Pause?
    let zone: TimeZone
    let pause: (Int) -> Void
    let resume: () -> Void

    init(current: Pause?, today: Int32, zone: TimeZone, pause: @escaping (Int) -> Void, resume: @escaping () -> Void) {
        self.current = current
        self.zone = zone
        self.pause = pause
        self.resume = resume
        _days = State(initialValue: current.map { Int($0.until - today) + 1 } ?? 7)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $days, in: 1...40) {
                        LabeledContent(current == nil ? "Pause for" : "Days left", value: days == 1 ? "1 day" : "\(days) days")
                    }
                } footer: {
                    Text("Prayer times stay visible. Until \(last), nothing counts as missed and no reminders are sent.")
                }
                if current != nil {
                    Section {
                        Button("End pause now", role: .destructive) {
                            resume()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(current == nil ? "Pause" : "Paused")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(current == nil ? "Pause" : "Save") {
                        pause(days)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }

    /// The last paused day, written out.
    private var last: String {
        var style = Date.FormatStyle().weekday(.wide).day().month(.abbreviated)
        style.timeZone = zone
        return Date.now.addingTimeInterval(Double(days - 1) * 86_400).formatted(style)
    }
}
