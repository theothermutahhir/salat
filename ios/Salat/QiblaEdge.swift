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

/// Whether the qibla compass is shown. Kept per device.
enum QiblaStyle: String {
    /// Shown. The name is the stored value from when the marker ran along the edge.
    case edge
    case off

    static let key = "qiblaStyle"
}

/// A small compass for the header. Its arrow points to the qibla and turns as
/// the phone does. It is grey while the phone is not level, since the reading
/// is poor then, and gold with a glow when the phone points at the qibla.
struct QiblaCompass: View {
    let city: City
    @EnvironmentObject private var location: LocationWatcher
    /// The arrow's angle, kept continuous so it never spins the long way round.
    @State private var angle = 0.0
    @State private var explains = false

    /// Degrees clockwise from the top of the phone to the qibla, -180...180.
    private var turn: Double? {
        guard let heading = location.heading else { return nil }
        let normal = ((Qibla.bearing(from: city) - heading).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return normal > 180 ? normal - 360 : normal
    }

    var body: some View {
        let turn = self.turn
        let live = turn != nil && location.flat
        let facing = live && abs(turn ?? 180) < 6
        let color = !live ? Theme.muted.opacity(0.45) : facing ? Theme.sun : Theme.primary
        Button {
            explains = true
        } label: {
            ZStack {
                Circle().fill(facing ? Theme.sun.opacity(0.18) : Theme.idle)
                Circle().strokeBorder(color.opacity(live ? 0.9 : 1), lineWidth: facing ? 2.5 : 1.5)
                // A mark at the top of the dial: the arrow meets it when you face the qibla.
                Capsule().fill(color).frame(width: 2.5, height: 5).offset(y: -15)
                Image(systemName: "location.north.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(color)
                    .rotationEffect(.degrees(live ? angle : 0))
            }
            .frame(width: 40, height: 40)
            .shadow(color: Theme.sun.opacity(facing ? 0.85 : 0), radius: 9)
            .animation(.easeOut(duration: 0.2), value: facing)
            .animation(.easeOut(duration: 0.2), value: live)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $explains) {
            Text(message(turn: turn, live: live, facing: facing))
                .font(Theme.font(.subheadline))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 250, alignment: .leading)
                .padding(16)
                .presentationCompactAdaptation(.popover)
        }
        .onAppear { if let turn { angle = turn } }
        .onChange(of: turn) { _, new in
            guard let new else { return }
            // Step by the shortest way from where the arrow is now.
            let delta = (new - angle).truncatingRemainder(dividingBy: 360)
            let shortest = delta > 180 ? delta - 360 : delta < -180 ? delta + 360 : delta
            withAnimation(.interactiveSpring(response: 0.3, dampingFraction: 0.85)) { angle += shortest }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: facing) { _, now in now }
        .accessibilityLabel("Qibla")
        .accessibilityValue(message(turn: turn, live: live, facing: facing))
    }

    private func message(turn: Double?, live: Bool, facing: Bool) -> String {
        guard let turn else { return "This device has no compass reading right now." }
        if !live { return "Hold the phone level, screen up, to find the qibla accurately." }
        if facing { return "You are facing the qibla." }
        return "The arrow points to the qibla: \(Int(abs(turn).rounded()))° to your \(turn > 0 ? "right" : "left")."
    }
}
