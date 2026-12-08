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

/// How the qibla is shown. Chosen per device, since it depends on the screen.
enum QiblaStyle: String {
    /// A tick travelling round the Dynamic Island.
    case island
    /// A bar sliding along the top edge.
    case edge
    case off

    static let key = "qiblaStyle"

    /// Phones with a Dynamic Island have the tallest status bar.
    @MainActor static var islandAvailable: Bool {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return false }
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        return (window?.safeAreaInsets.top ?? 0) >= 59
    }

    @MainActor static var preferred: QiblaStyle { islandAvailable ? .island : .edge }
}

/// Points to the qibla from the top of the screen, in the chosen style.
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
        // The island style falls back to the top edge on a device without an island.
        let chosen = QiblaStyle(rawValue: stored) ?? QiblaStyle.preferred
        let style = chosen == .island && !QiblaStyle.islandAvailable ? QiblaStyle.edge : chosen
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let width = proxy.size.width + insets.leading + insets.trailing
            ZStack(alignment: .topLeading) {
                switch style {
                case .island: QiblaIsland(signed: signed, facing: facing, width: width, inset: insets.top)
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

/// A gold tick that travels round the Dynamic Island like a small compass:
/// at the top of the island you are facing the qibla. Arrows either side say
/// which way to turn, and both light up when you are facing it.
private struct QiblaIsland: View {
    let signed: Double
    let facing: Bool
    let width: CGFloat
    let inset: CGFloat

    var body: some View {
        // The island's place on screen is not published; these match current iPhones closely.
        let island = CGRect(x: width / 2 - 63, y: inset >= 62 ? 14 : 11, width: 126, height: 37)
        let ring = QiblaTrack(rect: island.insetBy(dx: -6, dy: -6))
        let place = (signed / 360 + 1).truncatingRemainder(dividingBy: 1)
        let length = 0.09
        let stroke = StrokeStyle(lineWidth: facing ? 6 : 4.5, lineCap: .round)
        ZStack(alignment: .topLeading) {
            ring.path.stroke(Theme.ink.opacity(0.12), lineWidth: 3)
            // Drawn three times so the tick stays whole where the path begins and ends.
            ForEach([-1.0, 0, 1], id: \.self) { wrap in
                ring.path.trim(from: place - length / 2 + wrap, to: place + length / 2 + wrap).stroke(Theme.sun, style: stroke)
            }
            .shadow(color: Theme.sun.opacity(facing ? 0.9 : 0), radius: 6)
            arrow(right: false, lit: facing || signed < 0).position(x: island.minX - 22, y: island.midY)
            arrow(right: true, lit: facing || signed > 0).position(x: island.maxX + 22, y: island.midY)
        }
    }

    private func arrow(right: Bool, lit: Bool) -> some View {
        // Brighter the further there is to turn.
        let strength = facing ? 1 : min(1, max(0.4, abs(signed) / 90))
        return Chevron(right: right)
            .stroke(lit ? Theme.sun.opacity(strength) : Theme.ink.opacity(0.15),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            .frame(width: 7, height: 14)
    }
}

/// A bar that slides along the top edge while the qibla is ahead; centred
/// means you are facing it. Further round than that, it parks in the corner
/// on that side as an arrow, doubled when the qibla is behind you.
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
            // In the status bar's row, outside the clock and the icons.
            let right = signed > 0
            let y = notch ? insets.top + 12 : max(insets.top, 20) / 2 + (rounded ? 4 : 0)
            HStack(spacing: 3) {
                Chevron(right: right).stroke(Theme.sun, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                    .frame(width: 8, height: 16)
                if abs(signed) > 150 {
                    Chevron(right: right).stroke(Theme.sun.opacity(0.6), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 8, height: 16)
                }
            }
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
            .shadow(color: Theme.sun.opacity(0.7), radius: 5)
            .position(x: right ? width - (rounded ? 26 : 14) : (rounded ? 26 : 14), y: y)
        }
    }
}

/// A rounded rectangle walked clockwise from the middle of its top edge.
private struct QiblaTrack {
    let rect: CGRect

    var path: Path {
        let r = rect.height / 2
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.midY), radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.midY), radius: r, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        return path
    }
}
