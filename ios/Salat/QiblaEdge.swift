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

/// A marker that runs around the edge of the screen, like a scroll bar, and
/// points to the qibla. Turn until it sits at the top and you are facing it.
///
/// It hugs the very edge of the display. A Dynamic Island floats a little
/// below that edge, so the marker passes above it. A notch is cut into the
/// edge itself, so on those phones the top of the track drops below the notch.
struct QiblaEdge: View {
    /// Degrees clockwise from the top of the device to the qibla.
    let turn: Double

    private let thickness: CGFloat = 5
    /// How much of the edge the marker covers.
    private let length = 0.07

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let size = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                              height: proxy.size.height + insets.top + insets.bottom)
            // Phones with rounded displays have a home indicator; older ones are square.
            let rounded = insets.bottom > 0
            // The island leaves a taller status bar than a notch does.
            let notch = rounded && insets.top < 51
            let top = notch ? insets.top : 0
            let track = Track(rect: CGRect(x: 0, y: top, width: size.width, height: size.height - top)
                                .insetBy(dx: thickness / 2 + 2, dy: thickness / 2 + 2),
                              radius: rounded ? (notch ? 24 : 50) : 0)
            let normal = (turn.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
            let off = min(normal, 360 - normal)
            let facing = off < 6
            let place = track.fraction(forDegrees: normal)
            ZStack {
                ForEach([-1.0, 0, 1], id: \.self) { wrap in
                    track.path
                        .trim(from: place - length / 2 + wrap, to: place + length / 2 + wrap)
                        .stroke(facing ? Theme.sun : Theme.sun.opacity(0.85),
                                style: StrokeStyle(lineWidth: facing ? thickness + 2 : thickness, lineCap: .round))
                }
            }
            .shadow(color: Theme.sun.opacity(facing ? 0.9 : 0), radius: 8)
            .frame(width: size.width, height: size.height)
            .offset(x: -insets.leading, y: -insets.top)
            .animation(.easeOut(duration: 0.15), value: place)
            .sensoryFeedback(.impact(weight: .light), trigger: facing) { _, now in now }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("Qibla")
        .accessibilityValue(description)
    }

    private var description: String {
        let normal = (turn.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        if min(normal, 360 - normal) < 6 { return "Straight ahead" }
        return normal < 180 ? "\(Int(normal)) degrees to your right" : "\(Int(360 - normal)) degrees to your left"
    }

    /// A rounded rectangle walked clockwise from the middle of its top edge.
    struct Track {
        let rect: CGRect
        let radius: CGFloat

        var path: Path {
            let r = min(radius, min(rect.width, rect.height) / 2)
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
            path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
            path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            path.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
            path.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            path.closeSubpath()
            return path
        }

        /// How far along the track, from 0 to 1, the point lies where a line
        /// from the centre at this angle (clockwise from up) meets the edge.
        func fraction(forDegrees degrees: Double) -> Double {
            let angle = degrees * .pi / 180
            let dx = sin(angle), dy = -cos(angle)
            let halfW = rect.width / 2, halfH = rect.height / 2
            // Where the ray leaves the rectangle, measured from its centre.
            let scale = min(dx == 0 ? .infinity : halfW / abs(dx), dy == 0 ? .infinity : halfH / abs(dy))
            let x = dx * scale, y = dy * scale
            // Distance walked clockwise from the top middle to that point, corners taken as square.
            let walked: Double
            if abs(y + halfH) < 0.001, x >= 0 { walked = x }                                   // top, right half
            else if abs(x - halfW) < 0.001 { walked = halfW + (y + halfH) }                    // right side
            else if abs(y - halfH) < 0.001 { walked = halfW + rect.height + (halfW - x) }      // bottom
            else if abs(x + halfW) < 0.001 { walked = halfW + rect.height + rect.width + (halfH - y) } // left side
            else { walked = halfW + 2 * rect.height + rect.width + (x + halfW) }               // top, left half
            return walked / (2 * (rect.width + rect.height))
        }
    }
}
