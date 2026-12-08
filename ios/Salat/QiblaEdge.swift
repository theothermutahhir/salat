import SwiftUI

enum Qibla {
    /// The compass bearing from a city to the Kaaba, in degrees clockwise from north.
    static func bearing(from city: City) -> Double {
        let kaaba = (latitude: 21.4225, longitude: 39.8262)
        let phi1 = city.latitude * .pi / 180, phi2 = kaaba.latitude * .pi / 180
        let delta = (kaaba.longitude - city.longitude) * .pi / 180
        let y = sin(delta) * cos(phi2)
        let x = cos(phi1) * sin(phi2) - sin(phi1) * cos(phi2) * cos(delta)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
}

/// Whether the qibla marker is shown. Kept per device.
enum QiblaStyle: String {
    case edge
    case off

    static let key = "qiblaStyle"
}

/// Points to the qibla from the top of the screen.
struct QiblaIndicator: View {
    /// Degrees clockwise from the top of the device to the qibla.
    let turn: Double
    @AppStorage(QiblaStyle.key) private var stored = ""

    /// The turn as -180...180: negative is to the left.
    private var signed: Double {
        let normal = (turn.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return normal > 180 ? normal - 360 : normal
    }

    var body: some View {
        let signed = self.signed
        let facing = abs(signed) < 6
        let style = QiblaStyle(rawValue: stored) ?? .edge
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let width = proxy.size.width + insets.leading + insets.trailing
            ZStack(alignment: .topLeading) {
                switch style {
                case .edge: QiblaTopEdge(signed: signed, facing: facing, width: width, insets: insets)
                case .off: EmptyView()
                }
            }
            .frame(width: width, height: proxy.size.height + insets.top + insets.bottom, alignment: .topLeading)
            .offset(x: -insets.leading, y: -insets.top)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .sensoryFeedback(.impact(weight: .light), trigger: facing) { _, now in now && style != .off }
        .accessibilityElement()
        .accessibilityLabel("Qibla")
        .accessibilityValue(facing ? "Straight ahead"
                            : signed > 0 ? "\(Int(signed)) degrees to your right" : "\(Int(-signed)) degrees to your left")
        .accessibilityHidden(style == .off)
    }
}

/// A chevron pointing left or right.
private struct Chevron: Shape {
    let right: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tip = right ? rect.maxX : rect.minX, tail = right ? rect.minX : rect.maxX
        path.move(to: CGPoint(x: tail, y: rect.minY))
        path.addLine(to: CGPoint(x: tip, y: rect.midY))
        path.addLine(to: CGPoint(x: tail, y: rect.maxY))
        return path
    }
}

/// A bar that slides along the top edge while the qibla is ahead; centred
/// means you are facing it. Further round than that, an arrow on that side of
/// the screen says which way to turn, doubled when the qibla is behind you.
///
/// The bar hugs the very edge of the display. A Dynamic Island floats a
/// little below that edge, so the bar passes above it. A notch is cut into
/// the edge itself, so there the bar sits just below the notch.
private struct QiblaTopEdge: View {
    let signed: Double
    let facing: Bool
    let width: CGFloat
    let insets: EdgeInsets

    private let thickness: CGFloat = 5
    private let ahead = 50.0

    var body: some View {
        // Phones with rounded displays have a home indicator; older ones are square.
        let rounded = insets.bottom > 0
        let notch = rounded && insets.top < 51
        let corner: CGFloat = rounded ? 56 : 8
        let top = (notch ? insets.top : 0) + thickness / 2 + 2
        if abs(signed) <= ahead {
            let span = width - 2 * corner - 64
            Capsule()
                .fill(Theme.sun)
                .frame(width: 64, height: facing ? thickness + 2 : thickness)
                .shadow(color: Theme.sun.opacity(facing ? 0.9 : 0), radius: 8)
                .position(x: width / 2 + span / 2 * signed / ahead, y: top)
        } else {
            // Large, in the empty middle of the navigation bar, offset to the side to turn towards.
            let right = signed > 0
            let line = StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
            HStack(spacing: 5) {
                Chevron(right: right).stroke(Theme.sun, style: line).frame(width: 13, height: 28)
                if abs(signed) > 150 {
                    Chevron(right: right).stroke(Theme.sun.opacity(0.6), style: line).frame(width: 13, height: 28)
                }
            }
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
            .padding(.horizontal, 7)
            .padding(.vertical, 9)
            .background(Theme.ink.opacity(0.82), in: Capsule())
            .shadow(color: Theme.sun.opacity(0.5), radius: 6)
            .position(x: width / 2 + (right ? 48 : -48), y: insets.top + 22)
        }
    }
}
