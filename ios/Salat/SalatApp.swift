import CloudKit
import SwiftUI

@main
@MainActor
struct SalatApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var state = AppDelegate.state
    @ObservedObject private var notifications = AppDelegate.notifications
    @ObservedObject private var circles = CircleStore.shared
    @StateObject private var location = LocationWatcher()

    var body: some Scene {
        WindowGroup {
            TodayView(status: notifications.status, save: save)
                .environmentObject(state)
                .environmentObject(circles)
                .environmentObject(location)
                .environment(\.font, Theme.font(.body))
                .task { await refresh() }
                .onAppear { location.watchHeading(true) }
                .onChange(of: scenePhase) { _, phase in
                    location.watchHeading(phase == .active)
                    if phase == .active { Task { await refresh() } }
                }
                .onChange(of: state.preferences) { _, _ in reschedule() }
                .onChange(of: state.log) { _, _ in
                    // Marking a prayer withdraws the reminder that it is about to end.
                    reschedule()
                    Task { await publish() }
                }
                .onChange(of: state.name) { _, _ in Task { await publish() } }
        }
    }

    private func save(_ value: Preferences) {
        state.save(value)
        reschedule(requestPermission: value.wantsReminders)
    }

    /// Recomputes what the widget and the Watch show, and refills the reminder queue.
    private func reschedule(requestPermission: Bool = false) {
        if let city = state.preferences.city {
            state.save(PrayerCore.cache(now: .now, preferences: state.preferences, city: city))
        }
        notifications.log = state.log
        notifications.refresh(state.preferences, requestPermission: requestPermission)
    }

    private func refresh() async {
        #if DEBUG
        seedDemo()
        #endif
        reschedule()
        location.check(against: state.preferences.city)
        await circles.refresh()
        await publish()
    }

    #if DEBUG
    /// The city where the prayer named by SALAT_DEMO_PRAYER is open now and nearest to half over.
    private func demoCity() -> City {
        let wanted = ProcessInfo.processInfo.environment["SALAT_DEMO_PRAYER"] ?? "Asr"
        let cities = [
            City(name: "Amsterdam", region: "Netherlands", latitude: 52.3676, longitude: 4.9041, zone: "Europe/Amsterdam"),
            City(name: "London", region: "United Kingdom", latitude: 51.5074, longitude: -0.1278, zone: "Europe/London"),
            City(name: "Istanbul", region: "Türkiye", latitude: 41.0082, longitude: 28.9784, zone: "Europe/Istanbul"),
            City(name: "Karachi", region: "Pakistan", latitude: 24.8607, longitude: 67.0011, zone: "Asia/Karachi"),
            City(name: "Dhaka", region: "Bangladesh", latitude: 23.8103, longitude: 90.4125, zone: "Asia/Dhaka"),
            City(name: "Kuala Lumpur", region: "Malaysia", latitude: 3.139, longitude: 101.6869, zone: "Asia/Kuala_Lumpur"),
            City(name: "Tokyo", region: "Japan", latitude: 35.6762, longitude: 139.6503, zone: "Asia/Tokyo"),
            City(name: "Sydney", region: "Australia", latitude: -33.8688, longitude: 151.2093, zone: "Australia/Sydney"),
            City(name: "Auckland", region: "New Zealand", latitude: -36.8509, longitude: 174.7645, zone: "Pacific/Auckland"),
            City(name: "Honolulu", region: "Hawaii, United States", latitude: 21.3069, longitude: -157.8583, zone: "Pacific/Honolulu"),
            City(name: "Los Angeles", region: "California, United States", latitude: 34.0522, longitude: -118.2437, zone: "America/Los_Angeles"),
            City(name: "Chicago", region: "Illinois, United States", latitude: 41.8781, longitude: -87.6298, zone: "America/Chicago"),
            City(name: "Toronto", region: "Canada", latitude: 43.6532, longitude: -79.3832, zone: "America/Toronto"),
            City(name: "Buenos Aires", region: "Argentina", latitude: -34.6037, longitude: -58.3816, zone: "America/Argentina/Buenos_Aires"),
            City(name: "Praia", region: "Cape Verde", latitude: 14.933, longitude: -23.5133, zone: "Atlantic/Cape_Verde"),
        ]
        let now = Date()
        func distance(_ city: City) -> Double {
            let schedule = PrayerCore.cache(now: now, preferences: Preferences(city: city), city: city)
            guard let window = Moment(now: now, schedule: schedule)?.current?.window, window.prayer.name == wanted,
                  let start = window.start, let end = window.end else { return 1 }
            return abs(now.timeIntervalSince(start) / end.timeIntervalSince(start) - 0.5)
        }
        return cities.min { distance($0) < distance($1) }!
    }

    /// Launched with SALAT_DEMO set, a fresh install shows a filled-in day. Used for CI screenshots.
    private func seedDemo() {
        guard ProcessInfo.processInfo.environment["SALAT_DEMO"] != nil else { return }
        defer {
            if let city = state.preferences.city { circles.showDemo(day: Clock.civilDay(at: .now, in: city.timeZone)) }
        }
        guard state.preferences.city == nil else { return }
        let city = demoCity()
        // The script that takes the picture sets the clock in the status bar to match.
        try? city.zone.write(to: URL.documentsDirectory.appending(path: "demo-zone"), atomically: true, encoding: .utf8)
        state.save(Preferences(city: city))
        let day = Clock.civilDay(at: .now, in: city.timeZone)
        // A few weeks of history, with gaps, so the consistency wall and qaza have something to show.
        for back in 1...24 {
            for prayer in Prayer.allCases {
                // Two days in three are complete; the third has a gap or a prayer made up.
                let roll = back % 3 == 0 ? (back * 7 + Int(prayer.rawValue) * 13) % 10 : 0
                if roll < 7 { state.set(.prayed, prayer, on: day - Int32(back)) } else if roll == 7 { state.set(.madeUp, prayer, on: day - Int32(back)) }
            }
        }
        state.backdate(since: day - 24)
        // Today: everything whose time has passed is prayed, so the open prayer is the one thing left.
        if let moment = Moment(now: .now, schedule: PrayerCore.cache(now: .now, preferences: state.preferences, city: city)) {
            for prayer in Prayer.allCases where PrayerLog.position(prayer, on: day) <= moment.lastEnded {
                state.set(.prayed, prayer, on: day)
            }
        }
    }
    #endif

    private func publish() async {
        guard let city = state.preferences.city else { return }
        let now = Date()
        guard let moment = Moment(now: now, schedule: PrayerCore.cache(now: now, preferences: state.preferences, city: city)) else { return }
        await circles.publish(.init(id: state.memberID, name: state.name, day: moment.day,
                                    mask: state.log.mask(on: moment.day),
                                    streak: state.log.run(lastEnded: moment.lastEnded, latestStarted: moment.latestStarted),
                                    total: state.log.days.values.reduce(0) { $0 + PrayerLog(days: [0: $1]).count(on: 0) }))
    }
}

/// Opening a circle link hands the invitation to the scene, which SwiftUI's
/// own lifecycle does not surface.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    static let state = AppState()
    static let notifications = NotificationScheduler()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // A notification action can launch the app without creating a scene.
        _ = Self.notifications
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let metadata = options.cloudKitShareMetadata { join(metadata) }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        join(metadata)
    }

    private func join(_ metadata: CKShare.Metadata) {
        Task { @MainActor in await CircleStore.shared.accept(metadata) }
    }
}
