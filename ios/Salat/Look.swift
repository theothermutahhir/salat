import SwiftUI

/// Choices for how the Today screen is dressed. Kept per device.
enum Look {
    static let backdropKey = "look.backdrop"
    static let panesKey = "look.panes"
    static let rowKey = "look.row"

    /// What fills the screen behind everything.
    enum Backdrop: String, CaseIterable {
        case plain, pattern, tinted

        var label: String {
            switch self {
            case .plain: "Plain"
            case .pattern: "Pattern"
            case .tinted: "Pattern in the prayer's colour"
            }
        }
    }

    /// How cards and prayer rows are filled.
    enum Panes: String, CaseIterable {
        case solid, glass

        var label: String { self == .solid ? "Solid" : "Tinted glass" }
    }

    /// The pattern on the open prayer's row.
    enum RowPattern: String, CaseIterable {
        case off, subtle, strong

        var label: String {
            switch self {
            case .off: "Off"
            case .subtle: "Subtle"
            case .strong: "Strong"
            }
        }

        var strength: Double {
            switch self {
            case .off: 0
            case .subtle: 0.09
            case .strong: 0.2
            }
        }
    }
}

/// The whole screen's background: the current prayer's pattern in fine lines.
struct Backdrop: View {
    let schedule: ScheduleCache?
    @AppStorage(Look.backdropKey) private var stored = Look.Backdrop.plain.rawValue

    var body: some View {
        let choice = Look.Backdrop(rawValue: stored) ?? .plain
        ZStack {
            Theme.paper
            if choice != .plain {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let moment = schedule.flatMap { Moment(now: context.date, schedule: $0) }
                    let prayer = moment?.current?.window.prayer ?? moment?.next?.window.prayer ?? .isha
                    ZStack {
                        if choice == .tinted { Theme.color(for: prayer).opacity(0.16) }
                        PatternBackground(style: Self.style(for: prayer, day: moment?.day ?? 0), color: .clear,
                                          strength: 0.04, ink: choice == .tinted ? Theme.color(for: prayer) : Theme.muted, mono: true)
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    /// Bold in drawing and faint in colour: a few very large stars in broad bands, barely darker than the paper.
    private static func style(for prayer: Prayer, day: Int32) -> PatternStyle {
        var style = PatternStyle.of(prayer, day: day)
        style.tile *= 2.6
        style.band = 15
        style.detail = 1
        return style
    }
}

/// A fill for a card or row: solid, or glass tinted with the same colour.
struct PaneFill<S: Shape>: View {
    let tint: Color
    let shape: S
    /// How much of the tint shows over the glass.
    var strength = 0.5
    @AppStorage(Look.panesKey) private var stored = Look.Panes.solid.rawValue

    var body: some View {
        if stored == Look.Panes.glass.rawValue {
            if #available(iOS 26, *) {
                Color.clear.glassEffect(.regular.tint(tint.opacity(strength)), in: shape)
            } else {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(tint.opacity(strength))
                    shape.stroke(.white.opacity(0.22), lineWidth: 1)
                }
            }
        } else {
            shape.fill(tint)
        }
    }
}

extension View {
    func pane(_ tint: Color, radius: CGFloat, strength: Double = 0.5) -> some View {
        background { PaneFill(tint: tint, shape: RoundedRectangle(cornerRadius: radius, style: .continuous), strength: strength) }
    }
}
