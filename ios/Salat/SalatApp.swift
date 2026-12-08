import CloudKit
import SwiftUI

@main
@MainActor
struct SalatApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var state = AppState()
    @StateObject private var notifications = NotificationScheduler()
    @ObservedObject private var circles = CircleStore.shared

    var body: some Scene {
        WindowGroup {
            TodayView(status: notifications.status, save: save, toggle: toggle)
                .environmentObject(state)
                .environmentObject(circles)
                .task { await refresh() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await refresh() } }
                }
                .onChange(of: state.preferences) { _, _ in reschedule() }
                .onChange(of: state.completions) { _, _ in Task { await publish() } }
                .onChange(of: state.name) { _, _ in Task { await publish() } }
        }
    }

    private func save(_ value: Preferences) {
        state.save(value)
        reschedule(requestPermission: value.wantsReminders)
    }

    private func toggle(_ prayer: Prayer, on day: Int32) {
        state.toggle(prayer, on: day)
    }

    /// Recomputes what the widget and the Watch show, and refills the reminder queue.
    private func reschedule(requestPermission: Bool = false) {
        if let city = state.preferences.city {
            state.save(PrayerCore.cache(now: .now, preferences: state.preferences, city: city))
        }
        notifications.refresh(state.preferences, requestPermission: requestPermission)
    }

    private func refresh() async {
        #if DEBUG
        seedDemo()
        #endif
        reschedule()
        await circles.refresh()
        await publish()
    }

    #if DEBUG
    /// Launched with SALAT_DEMO set, a fresh install shows a filled-in day. Used for CI screenshots.
    private func seedDemo() {
        guard ProcessInfo.processInfo.environment["SALAT_DEMO"] != nil, state.preferences.city == nil else { return }
        let city = City(name: "Amsterdam", region: "Netherlands", latitude: 52.3676, longitude: 4.9041, zone: "Europe/Amsterdam")
        state.save(Preferences(city: city))
        let day = Clock.civilDay(at: .now, in: city.timeZone)
        state.toggle(.fajr, on: day)
        state.toggle(.dhuhr, on: day)
    }
    #endif

    private func publish() async {
        guard let city = state.preferences.city else { return }
        let day = Clock.civilDay(at: .now, in: city.timeZone)
        await circles.publish(.init(id: state.memberID, name: state.name, day: day,
                                    mask: state.completions.masks[day] ?? 0,
                                    streak: state.completions.streak(today: day),
                                    total: state.completions.total))
    }
}

/// Opening a circle link hands the invitation to the scene, which SwiftUI's
/// own lifecycle does not surface.
final class AppDelegate: NSObject, UIApplicationDelegate {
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
