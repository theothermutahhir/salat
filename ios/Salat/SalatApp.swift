import SwiftUI

@main
@MainActor
struct SalatApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("salat.preferences") private var saved = Data()
    @StateObject private var progress = PrayerProgress()
    @StateObject private var notifications = NotificationScheduler()
    @State private var preferences = Preferences()

    var body: some Scene {
        WindowGroup {
            TodayView(preferences: preferences, status: notifications.status, progress: progress, save: save)
                .task {
                    if let stored = try? JSONDecoder().decode(Preferences.self, from: saved) {
                        preferences = stored
                    }
                    if let city = preferences.city { progress.publish(city: city) }
                    notifications.refresh(preferences)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        if let city = preferences.city { progress.publish(city: city) }
                        notifications.refresh(preferences)
                    }
                }
        }
    }

    private func save(_ value: Preferences) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        saved = data
        preferences = value
        if let city = value.city { progress.publish(city: city) }
        notifications.refresh(value, requestPermission: value.wantsReminders)
    }
}
