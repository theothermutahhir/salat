import SwiftUI

/// The day drawn to scale: each prayer window is as tall as it is long, and a
/// marker shows the present, so the time left is something you can see.
struct DayTimeline: View {
    @AppStorage(Look.rowKey) private var storedPattern = Look.RowPattern.subtle.rawValue
    private var pattern: Look.RowPattern { Look.RowPattern(rawValue: storedPattern) ?? .subtle }
    let windows: [PrayerWindow]
    let now: Date
    let zone: TimeZone
    let mark: (Prayer) -> Mark
    /// Records a prayer as prayed on time, made up later, or not prayed.
    let set: (PrayerWindow, Mark) -> Void

    @State private var asking: PrayerWindow?

    private let perHour: CGFloat = 26
    private let minimum: CGFloat = 48
    private let gap: CGFloat = 4
    private let gutter: CGFloat = 46

    private struct Block: Identifiable {
        let window: PrayerWindow
        let y: CGFloat
        let height: CGFloat
        var id: Prayer { window.prayer }
    }

    private struct Layout {
        var blocks: [Block] = []
        var height: CGFloat = 0
        /// Times and their heights, in order, for placing anything else.
        var anchors: [(date: Date, y: CGFloat)] = []

        func y(for date: Date) -> CGFloat? {
            guard let first = anchors.first, let last = anchors.last, date >= first.date, date <= last.date else { return nil }
            for (a, b) in zip(anchors, anchors.dropFirst()) where date >= a.date && date <= b.date {
                let span = b.date.timeIntervalSince(a.date)
                let part = span > 0 ? date.timeIntervalSince(a.date) / span : 0
                return a.y + (b.y - a.y) * CGFloat(part)
            }
            return nil
        }
    }

    private var layout: Layout {
        var result = Layout()
        let starts = windows.compactMap(\.start)
        guard let first = starts.min(), let last = starts.max() else {
            for window in windows {
                result.blocks.append(Block(window: window, y: result.height, height: minimum))
                result.height += minimum + gap
            }
            return result
        }
        let origin = first.addingTimeInterval(-1800)
        // A long night is drawn at most five hours tall.
        let limit = last.addingTimeInterval(5 * 3600)
        var cursor: CGFloat = 0
        result.anchors.append((origin, 0))
        for window in windows {
            guard let start = window.start else {
                result.blocks.append(Block(window: window, y: cursor, height: minimum))
                cursor += minimum + gap
                continue
            }
            let end = min(window.end ?? start.addingTimeInterval(3600), limit)
            let y = max(cursor, CGFloat(start.timeIntervalSince(origin) / 3600) * perHour)
            let height = max(minimum, CGFloat(end.timeIntervalSince(start) / 3600) * perHour - gap)
            result.blocks.append(Block(window: window, y: y, height: height))
            result.anchors.append((start, y))
            result.anchors.append((end, y + height))
            cursor = y + height + gap
        }
        result.height = max(cursor - gap, 0)
        return result
    }

    var body: some View {
        let layout = self.layout
        ZStack(alignment: .topLeading) {
            let present = layout.y(for: now)
            // An hour label that would sit under the present time is left out.
            ForEach(hourMarks(layout).filter { mark in present.map { abs($0 - mark.y) > 13 } ?? true }) { mark in
                Text(hourLabel(mark.date))
                    .font(Theme.font(.caption2))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Theme.muted)
                    .frame(width: gutter - 8, alignment: .leading)
                    .offset(y: mark.y - 7)
                    .accessibilityHidden(true)
            }
            // Hour lines behind the rows, as in a calendar's day view; they show in the gaps.
            ForEach(hourLines(layout), id: \.self) { y in
                Rectangle()
                    .fill(Theme.muted.opacity(0.22))
                    .frame(height: 1)
                    .padding(.leading, gutter)
                    .offset(y: y)
                    .accessibilityHidden(true)
            }
            ForEach(layout.blocks) { block in
                row(block)
                    .frame(height: block.height)
                    .padding(.leading, gutter)
                    .offset(y: block.y)
            }
            if let y = layout.y(for: now) {
                // The present: its time and a dot in the margin. The open row shows the rest by filling up.
                HStack(spacing: 3) {
                    Text(Clock.time(now, in: zone))
                        .font(Theme.font(.caption2, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Circle().frame(width: 8, height: 8)
                }
                .foregroundStyle(Theme.nowLine)
                .frame(width: gutter - 3, alignment: .trailing)
                .offset(y: y - 7)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: layout.height, alignment: .top)
    }

    private func smallPattern(for prayer: Prayer) -> PatternStyle {
        var style = PatternStyle.of(prayer, day: 0)
        style.tile *= 0.9
        style.detail = min(style.detail, 1)
        style.band = 2.6
        return style
    }

    private struct HourMark: Identifiable {
        let date: Date
        let y: CGFloat
        var id: Date { date }
    }

    private func hourMarks(_ layout: Layout) -> [HourMark] {
        guard let first = layout.anchors.first?.date else { return [] }
        let midnight = Clock.calendar(in: zone).startOfDay(for: first)
        var marks: [HourMark] = []
        for hour in stride(from: 0, through: 48, by: 3) {
            let date = midnight.addingTimeInterval(Double(hour) * 3600)
            guard let y = layout.y(for: date) else { continue }
            // Skip a label that would sit on top of the one before it.
            if let previous = marks.last, y - previous.y < 16 { continue }
            marks.append(HourMark(date: date, y: y))
        }
        return marks
    }

    private func hourLines(_ layout: Layout) -> [CGFloat] {
        guard let first = layout.anchors.first?.date else { return [] }
        let midnight = Clock.calendar(in: zone).startOfDay(for: first)
        return (0...48).compactMap { layout.y(for: midnight.addingTimeInterval(Double($0) * 3600)) }
    }

    private func hourLabel(_ date: Date) -> String {
        var style = Date.FormatStyle().hour()
        style.timeZone = zone
        return date.formatted(style)
    }

    private func row(_ block: Block) -> some View {
        let window = block.window
        let state = mark(window.prayer)
        let done = state.isDone
        let missed = !done && (window.end.map { $0 <= now } ?? false)
        let open = window.contains(now)
        let upcoming = window.start.map { $0 > now } ?? true
        let fill = done ? Theme.doneFill : open ? Theme.color(for: window.prayer) : Theme.idle
        let ink = done ? Theme.doneInk : open ? Color.white : missed ? Theme.warm : Theme.idleInk
        let times = [window.start, window.end].map { $0.map { Clock.time($0, in: zone) } ?? "—" }

        return Button {
            // An open prayer is simply prayed. One that has passed could mean either thing, so it asks.
            if done { set(window, .none) } else if missed { asking = window } else { set(window, .prayed) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: window.prayer.symbol)
                    .font(Theme.font(.subheadline))
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(window.prayer.name).font(Theme.font(.body, weight: .semibold))
                    Text("\(state == .madeUp ? "Made up · " : missed ? "Missed · " : "")\(times[0]) – \(times[1])")
                        .font(Theme.font(.subheadline, weight: .medium))
                        .monospacedDigit()
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(Theme.font(.title2))
                    .opacity(upcoming && !done ? 0.35 : 1)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(ink)
            .background {
                // The part of an open prayer that has already passed is shaded, from the top down.
                GeometryReader { proxy in
                    ZStack(alignment: .top) {
                        PaneFill(tint: fill, shape: Rectangle(), strength: open && !done ? 0.8 : 0.5)
                        if open, !done, pattern != .off {
                            // The header's pattern for this prayer, smaller and faint.
                            PatternBackground(style: smallPattern(for: window.prayer), color: .clear, strength: pattern.strength, mono: true)
                        }
                        if open, !done, let start = window.start, let end = window.end, end > start {
                            // Lighten what is left and darken what has passed, so it shows on dark colours too.
                            Color.white.opacity(0.14)
                            Color.black.opacity(0.42)
                                .frame(height: proxy.size.height * min(1, max(0, now.timeIntervalSince(start) / end.timeIntervalSince(start))))
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        // Attached to the row itself, so the question appears beside the prayer it is about.
        .confirmationDialog("\(window.prayer.name) has passed",
                            isPresented: Binding(get: { asking?.prayer == window.prayer }, set: { if !$0 { asking = nil } }),
                            titleVisibility: .visible) {
            Button("I prayed it on time") { set(window, .prayed) }
            Button("I made it up later") { set(window, .madeUp) }
        }
        // Not .disabled, which would grey the row out further.
        .allowsHitTesting(!upcoming || done)
        .contextMenu {
            if !upcoming || done {
                Button("I prayed it on time", systemImage: "checkmark.circle") { set(window, .prayed) }
                if !open { Button("I made it up later", systemImage: "arrow.uturn.backward.circle") { set(window, .madeUp) } }
                if done { Button("Not prayed", systemImage: "circle", role: .destructive) { set(window, .none) } }
            }
        }
        .sensoryFeedback(.success, trigger: done)
        .accessibilityLabel("\(window.prayer.name)\(open ? ", open now" : "")")
        .accessibilityValue("\(state == .madeUp ? "Made up. " : done ? "Prayed. " : missed ? "Missed. " : "")\(times[0]) to \(times[1])")
        .accessibilityHint(done ? "Marks it not done" : missed ? "Asks whether you prayed on time or made it up" : "Marks it prayed")
    }
}
