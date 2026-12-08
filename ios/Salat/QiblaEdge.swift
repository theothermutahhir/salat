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

/// Points to the qibla from the edges of the screen.
///
/// When the qibla is roughly ahead, a marker slides along the top edge like a
/// scroll bar; centred means you are facing it. When it is off to a side or
/// behind you, that edge lights up instead, to say which way to turn.
///
/// The top marker hugs the very edge of the display. A Dynamic Island floats
/// a little below that edge, so the marker passes above it. A notch is cut
/// into the edge itself, so on those phones the marker sits below the notch.
struct QiblaEdge: View {
    /// Degrees clockwise from the top of the device to the qibla.
    let turn: Double

    private let thickness: CGFloat = 5
    /// The marker slides along the top while the qibla is within this many degrees of ahead.
    private let ahead = 50.0

    /// The turn as -180...180: negative is to the left.
    private var signed: Double {
        let normal = (turn.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return normal > 180 ? normal - 360 : normal
    }

    var body: some View {
        let signed = self.signed
        let facing = abs(signed) < 6
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let width = proxy.size.width + insets.leading + insets.trailing
            let height = proxy.size.height + insets.top + insets.bottom
            // Phones with rounded displays have a home indicator; older ones are square.
            let rounded = insets.bottom > 0
            // The island leaves a taller status bar than a notch does.
            let notch = rounded && insets.top < 51
            let corner: CGFloat = rounded ? 56 : 8
            let top = (notch ? insets.top : 0) + thickness / 2 + 2
            ZStack(alignment: .topLeading) {
                if abs(signed) <= ahead {
                    // Slides between the corners, never into them.
                    let span = width - 2 * corner - 64
                    Capsule()
                        .fill(Theme.sun)
                        .frame(width: 64, height: facing ? thickness + 2 : thickness)
                        .shadow(color: Theme.sun.opacity(facing ? 0.9 : 0), radius: 8)
                        .position(x: width / 2 + span / 2 * signed / ahead, y: top)
                        .animation(.easeOut(duration: 0.15), value: signed)
                } else if abs(signed) >= 180 - ahead {
                    glow(.bottom).frame(width: width * 0.5, height: 26).position(x: width / 2, y: height - 13)
                } else if signed < 0 {
                    glow(.leading).frame(width: 26, height: height * 0.4).position(x: 13, y: height / 2)
                } else {
                    glow(.trailing).frame(width: 26, height: height * 0.4).position(x: width - 13, y: height / 2)
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .offset(x: -insets.leading, y: -insets.top)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .sensoryFeedback(.impact(weight: .light), trigger: facing) { _, now in now }
        .accessibilityElement()
        .accessibilityLabel("Qibla")
        .accessibilityValue(facing ? "Straight ahead"
                            : signed > 0 ? "\(Int(signed)) degrees to your right" : "\(Int(-signed)) degrees to your left")
    }

    /// A soft light along one edge, brightest at the edge itself.
    private func glow(_ edge: Edge) -> some View {
        let point: UnitPoint = switch edge {
        case .leading: .leading
        case .trailing: .trailing
        case .bottom: .bottom
        case .top: .top
        }
        return Ellipse()
            .fill(RadialGradient(colors: [Theme.sun.opacity(0.95), Theme.sun.opacity(0)], center: point,
                                 startRadius: 0, endRadius: edge == .bottom ? 130 : 150))
            .blur(radius: 2)
    }
}
