import SwiftUI

/// Shown on first launch: three short pages on why the app exists and what
/// it does, then where the person is, which the prayer times depend on.
struct IntroView: View {
    @EnvironmentObject private var location: LocationWatcher
    /// Screenshots can open on a given page.
    @State private var page = Int(ProcessInfo.processInfo.environment["SALAT_INTRO_PAGE"] ?? "") ?? 0
    @State private var asked = false
    @State private var picksCity = false
    @State private var remindsStart = true
    @State private var remindsEnd = true
    let hasCity: Bool
    /// Start and end reminders are both already switched on in the saved settings.
    var reminding = false
    /// Called with the chosen city, or nil when one was already set, and which reminders are wanted:
    /// when a prayer starts, and before it ends.
    let finish: (City?, Bool, Bool) -> Void

    private let last = 3

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                step(prayer: .asr, title: "Why I built this",
                     text: "I get distracted easily. A notification when a prayer starts is easy to ignore: I'll get to it in five minutes, and before I know it the next prayer is here. I wanted to be reminded before I ran out of time, so I built this app. I also wanted to be more consistent, so I added streaks and ways to make up the prayers I couldn't pray on time.") {
                    reminderSample
                }
                .tag(0)
                step(prayer: .dhuhr, title: "Simple on purpose",
                     text: "Everything is in front of you. Have you prayed Asr? It's right there. The qibla finder is always at the top right. No ads and no sign-up: just an app I use myself and share, to help others be more consistent with their salah.") {
                    nowSample
                }
                .tag(1)
                step(prayer: .maghrib, title: "Build the habit together",
                     text: "Sharing with friends helps you stay accountable, so I built circles. Share with your loved ones, keep each other accountable, and pray together.") {
                    circleSample
                }
                .tag(2)
                step(prayer: .isha, title: "Where are you?",
                     text: "Prayer times depend on where you are. With your location, the app sets your city for you and warns you when you travel somewhere the times are different. Your location stays on this device.") {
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
                    // The city came with the person's saved settings, but this device still has to be asked
                    // for location and notifications.
                    reminderSwitch
                    if location.access == .undecided {
                        primary("Use my location") {
                            asked = true
                            location.ask()
                        }
                        Button("Not now") { finish(nil, remindsStart, remindsEnd) }
                            .font(Theme.font(.subheadline, weight: .medium))
                    } else {
                        primary("Done") { finish(nil, remindsStart, remindsEnd) }
                    }
                    Text("Your city is already set. Everything works without location; you change the city yourself when you travel.")
                        .font(Theme.font(.footnote))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                } else {
                    reminderSwitch
                    primary(location.locating ? "Finding your city…" : "Use my location") {
                        asked = true
                        location.ask()
                    }
                    .disabled(location.locating)
                    Button("Choose a city instead") { picksCity = true }
                        .font(Theme.font(.subheadline, weight: .medium))
                    Text(asked && location.access == .refused
                         ? "Location is off for this app. Choose your city by hand; you can turn location on later in iOS Settings."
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
            if asked, !hasCity, let city { finish(city, remindsStart, remindsEnd) }
        }
        .onChange(of: location.access) { _, access in
            // With a city already set, answering the location question either way finishes.
            if asked, hasCity, access != .undecided { finish(nil, remindsStart, remindsEnd) }
        }
        .sheet(isPresented: $picksCity) {
            CityPicker(here: location.here) { finish($0, remindsStart, remindsEnd) }.tint(Theme.primary)
        }
        .interactiveDismissDisabled()
        // Replayed from Settings on a device that is already set up, the reminder is not switched on unasked.
        .onAppear {
            if hasCity, location.access != .undecided {
                remindsStart = false
                remindsEnd = false
            }
        }
    }

    @ViewBuilder private var reminderSwitch: some View {
        if !reminding { reminderToggle }
    }

    /// Each reminder has its own switch, so someone can have only the one at the start.
    private var reminderToggle: some View {
        VStack(spacing: 6) {
            Toggle("Remind me when a prayer starts", isOn: $remindsStart)
            Toggle("Remind me 20 minutes before it ends", isOn: $remindsEnd)
        }
        .font(Theme.font(.subheadline, weight: .medium))
        .tint(Theme.primary)
        .padding(.bottom, 4)
    }

    private func step(prayer: Prayer, title: String, text: String, @ViewBuilder art: () -> some View) -> some View {
        VStack(spacing: 0) {
            ZStack {
                PatternBackground(style: .of(prayer, day: 0), color: Theme.color(for: prayer))
                    .overlay(Theme.color(for: prayer).opacity(0.35))
                art()
            }
            .frame(maxWidth: .infinity)
            .frame(height: 240)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .padding(16)
            VStack(spacing: 10) {
                Text(title).font(Theme.font(.title, weight: .semibold)).multilineTextAlignment(.center)
                Text(text).font(Theme.font(.body)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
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

    /// A reminder as it arrives: before the time runs out, not when it starts.
    private var reminderSample: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.badge.fill").font(.system(size: 24)).foregroundStyle(Theme.sun)
            VStack(alignment: .leading, spacing: 2) {
                Text("Asr ends in 20 minutes").font(Theme.font(.headline, weight: .semibold))
                Text("You still have time.").font(Theme.font(.subheadline)).opacity(0.85)
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(width: 290, alignment: .leading)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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
