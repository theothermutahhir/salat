import SwiftUI

/// Shown on first launch: what the parts of the app are, then where the
/// person is, which the prayer times depend on.
struct IntroView: View {
    @EnvironmentObject private var location: LocationWatcher
    /// Screenshots can open on a given page.
    @State private var page = Int(ProcessInfo.processInfo.environment["SALAT_INTRO_PAGE"] ?? "") ?? 0
    @State private var asked = false
    @State private var picksCity = false
    /// Called with the chosen city, or nil when one was already set.
    let hasCity: Bool
    let finish: (City?) -> Void

    private let last = 5

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                step(prayer: .fajr, title: "Salat with ADHD",
                     text: "Prayer times you can see, and one clear thing to do right now.") {
                    Image(systemName: "sun.horizon.fill").font(.system(size: 84)).foregroundStyle(Theme.sun)
                }
                .tag(0)
                step(prayer: .asr, title: "Now, and how long is left",
                     text: "The card at the top shows the prayer that is open, the time remaining, and one button to mark it prayed. Below it the day is drawn to scale, so a long window looks long and a short one looks short.") {
                    nowSample
                }
                .tag(1)
                step(prayer: .dhuhr, title: "Consistency that forgives",
                     text: "Each prayer is a tile. A day with all five turns into stars. A missed prayer is kept so you can make it up later (qaza), or clear it if you prayed without logging. If you cannot pray for a few days, pause: nothing counts as missed.") {
                    tilesSample
                }
                .tag(2)
                step(prayer: .maghrib, title: "Together",
                     text: "Start a circle with family or friends and send them the link. You see each other's five prayers for the day and how many each of you has prayed in a row.") {
                    circleSample
                }
                .tag(3)
                step(prayer: .fajr, title: "Qibla compass",
                     text: "A small compass beside your city points to the qibla while the phone is held level. It turns gold when you are facing it.") {
                    Image(systemName: "location.north.line.fill").font(.system(size: 84)).foregroundStyle(Theme.sun)
                }
                .tag(4)
                step(prayer: .isha, title: "Where are you?",
                     text: "Prayer times depend on where you are. With your location, Salat sets your city for you and warns you when you travel somewhere the times are different. Your location stays on this device.") {
                    Image(systemName: "location.circle.fill").font(.system(size: 84)).foregroundStyle(Theme.sun)
                }
                .tag(last)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            VStack(spacing: 10) {
                if page < last {
                    primary("Continue") { withAnimation { page += 1 } }
                    Button("Skip") { withAnimation { page = last } }
                        .font(Theme.font(.subheadline))
                } else if hasCity {
                    primary("Done") { finish(nil) }
                } else {
                    primary(location.locating ? "Finding your city…" : "Use my location") {
                        asked = true
                        location.ask()
                    }
                    .disabled(location.locating)
                    Button("Choose a city instead") { picksCity = true }
                        .font(Theme.font(.subheadline, weight: .medium))
                    Text(asked && location.access == .refused
                         ? "Location is off for Salat. Choose your city by hand; you can turn location on later in iOS Settings."
                         : "Everything works without location. You pick your city yourself, and change it yourself when you travel.")
                        .font(Theme.font(.footnote))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .frame(minHeight: 150, alignment: .top)
        }
        .background(Theme.paper)
        .foregroundStyle(Theme.ink)
        .onChange(of: location.here) { _, city in
            if asked, !hasCity, let city { finish(city) }
        }
        .sheet(isPresented: $picksCity) {
            CityPicker(here: location.here) { finish($0) }.tint(Theme.primary)
        }
        .interactiveDismissDisabled()
    }

    private func step(prayer: Prayer, title: String, text: String, @ViewBuilder art: () -> some View) -> some View {
        VStack(spacing: 0) {
            ZStack {
                PatternBackground(style: .of(prayer, day: 0), color: Theme.color(for: prayer))
                    .overlay(Theme.color(for: prayer).opacity(0.35))
                art()
            }
            .frame(maxWidth: .infinity)
            .frame(height: 300)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .padding(16)
            VStack(spacing: 10) {
                Text(title).font(Theme.font(.title, weight: .semibold)).multilineTextAlignment(.center)
                Text(text).font(Theme.font(.body)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 28)
            Spacer(minLength: 44)
        }
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.font(.headline, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .foregroundStyle(.white)
                .background(Theme.primary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var nowSample: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("NOW").font(Theme.font(.caption, weight: .semibold)).kerning(1).opacity(0.85)
            Text("Asr").font(Theme.font(.largeTitle, weight: .semibold))
            Text("1 h 12 min left").font(Theme.font(.headline, weight: .medium))
            ProgressView(value: 0.45).tint(Theme.sun)
            Text("I prayed Asr")
                .font(Theme.font(.subheadline, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(Theme.onSun)
                .background(Theme.sun, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(width: 240)
        .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityHidden(true)
    }

    /// A week of tiles: two complete days as stars, one missed, one made up.
    private var tilesSample: some View {
        Canvas { context, size in
            let tile = size.width / 7
            for day in 0..<7 {
                for prayer in 0..<5 {
                    let box = CGRect(x: CGFloat(day) * tile, y: CGFloat(prayer) * tile, width: tile, height: tile).insetBy(dx: 3, dy: 3)
                    let center = CGPoint(x: box.midX, y: box.midY)
                    if day == 2 || day == 5 {
                        context.fill(StarGeometry.star(center: center, apothem: tile / 2 - 1, sides: 8, rotation: .pi / 8, angle: 62 * .pi / 180),
                                     with: .color(.white))
                    } else if day == 3, prayer == 1 {
                        context.stroke(Path(roundedRect: box, cornerRadius: 6), with: .color(.white), lineWidth: 2)
                    } else {
                        context.fill(Path(roundedRect: box, cornerRadius: 6), with: .color(day == 1 && prayer == 3 ? Theme.sun : .white.opacity(0.85)))
                    }
                }
            }
        }
        .frame(width: 238, height: 170)
        .padding(16)
        .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityHidden(true)
    }

    private var circleSample: some View {
        VStack(spacing: 12) {
            ForEach(Array([("You", UInt8(7)), ("Amina", UInt8(15)), ("Yusuf", UInt8(3))].enumerated()), id: \.offset) { _, person in
                HStack(spacing: 10) {
                    Text(String(person.0.prefix(1)))
                        .font(Theme.font(.caption, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(.white.opacity(0.25), in: Circle())
                    Text(person.0).font(Theme.font(.subheadline, weight: .medium))
                    Spacer()
                    HStack(spacing: 5) {
                        ForEach(Prayer.allCases) { prayer in
                            Circle().fill(person.1 & prayer.bit != 0 ? Theme.sun : .white.opacity(0.3)).frame(width: 10, height: 10)
                        }
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(width: 250)
        .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityHidden(true)
    }
}
