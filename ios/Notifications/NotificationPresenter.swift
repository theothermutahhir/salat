import Foundation
import UserNotifications

final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let category = "prayer"
    static let nightCategory = "prayer.tahajjud"
    static let tahajjud: Int32 = -1
    static let prayed = "prayer.prayed"
    static let madeUp = "prayer.madeUp"

    private let state: AppState
    private let afterMark: @MainActor (AppState) async -> Void

    @MainActor
    init(state: AppState, afterMark: @escaping @MainActor (AppState) async -> Void = { _ in }) {
        self.state = state
        self.afterMark = afterMark
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let onTime = UNNotificationAction(identifier: Self.prayed, title: "I prayed", options: [])
        let later = UNNotificationAction(identifier: Self.madeUp, title: "I made it up later", options: [])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [onTime, later], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: Self.nightCategory, actions: [onTime], intentIdentifiers: [], options: [])
        ])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let content = response.notification.request.content
        let action = response.actionIdentifier
        guard action == Self.prayed || action == Self.madeUp,
              content.categoryIdentifier == Self.category || content.categoryIdentifier == Self.nightCategory,
              let day = content.userInfo["day"] as? Int32,
              let prayer = content.userInfo["prayer"] as? Int32 else {
            completionHandler()
            return
        }
        Task { @MainActor [state, afterMark] in
            defer { completionHandler() }
            guard !state.log.isPaused(day) else { return }
            if prayer == Self.tahajjud {
                guard action == Self.prayed else { return }
                state.setTahajjud(true, on: day)
            } else if let value = Prayer(rawValue: prayer) {
                if !state.log.isDone(value, on: day) {
                    state.set(action == Self.prayed ? .prayed : .madeUp, value, on: day)
                }
                await afterMark(state)
            }
        }
    }

    #if os(iOS)
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
    #endif
}
