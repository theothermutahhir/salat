import Combine
import Foundation
import UserNotifications

final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let category = "prayer"
    static let prayed = "prayer.prayed"

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let content = response.notification.request.content
        guard response.actionIdentifier == Self.prayed, content.categoryIdentifier == Self.category,
              let day = content.userInfo["day"] as? Int32,
              let prayer = content.userInfo["prayer"] as? Int32 else {
            completionHandler()
            return
        }
        Task { @MainActor in
            defer { completionHandler() }
            let state = AppDelegate.state
            guard !state.log.isPaused(day) else { return }
            if prayer == Self.tahajjud {
                state.setTahajjud(true, on: day)
            } else if let value = Prayer(rawValue: prayer) {
                if !state.log.isDone(value, on: day) {
                    state.set(.prayed, value, on: day)
                }
                await AppDelegate.notifications.updateAfterMark(state)
            }
        }
    }

    static let tahajjud: Int32 = -1

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

@MainActor
final class NotificationScheduler: ObservableObject {
    enum Status {
        case off, permissionRequired, denied, noTimes, scheduled(Date), failed
    }

    @Published private(set) var status = Status.off
    private let center = UNUserNotificationCenter.current()
    private let presenter = NotificationPresenter()
    private var pending: (Preferences, Bool)?
    private var worker: Task<Void, Never>?

    init() {
        center.delegate = presenter
        let action = UNNotificationAction(identifier: NotificationPresenter.prayed, title: "Prayed", options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: NotificationPresenter.category,
            actions: [action], intentIdentifiers: [], options: [])])
    }

    func updateAfterMark(_ state: AppState) async {
        log = state.log
        refresh(state.preferences)
        await worker?.value
    }

    private func reminderContent(day: Int32, prayer: Int32) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = NotificationPresenter.category
        content.userInfo = ["day": day, "prayer": prayer]
        return content
    }

    /// No reminders are scheduled for days inside a pause, and none about a
    /// prayer ending once it has been marked.
    var log = PrayerLog()

    func refresh(_ preferences: Preferences, requestPermission: Bool = false) {
        pending = (preferences, requestPermission || (pending?.1 ?? false))
        guard worker == nil else { return }
        worker = Task {
            while let (preferences, requestPermission) = pending {
                pending = nil
                await replaceSchedule(preferences, requestPermission: requestPermission)
            }
            worker = nil
        }
    }

    private func replaceSchedule(_ preferences: Preferences, requestPermission: Bool) async {
        let existing = await center.pendingNotificationRequests()
        let prayerIDs = existing.map(\.identifier).filter { $0.hasPrefix("prayer-") }

        guard let city = preferences.city, preferences.wantsReminders else {
            center.removePendingNotificationRequests(withIdentifiers: prayerIDs)
            status = .off
            return
        }

        do {
            var authorization = await center.notificationSettings().authorizationStatus
            if authorization == .notDetermined && requestPermission {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                authorization = await center.notificationSettings().authorizationStatus
            }
            switch authorization {
            case .authorized, .provisional, .ephemeral: break
            case .notDetermined:
                status = .permissionRequired
                return
            default:
                center.removePendingNotificationRequests(withIdentifiers: prayerIDs)
                status = .denied
                return
            }

            // Use an absolute UTC trigger so travelling does not move the registered city's alerts.
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = .gmt
            var requests: [(UNNotificationRequest, Date)] = []
            for item in PrayerCore.reminders(after: Date(), preferences: preferences, city: city) {
                guard let prayer = Prayer(rawValue: item.prayer) else { continue }
                let due = Date(timeIntervalSince1970: Double(item.due))
                let boundary = Date(timeIntervalSince1970: Double(item.boundary))
                if log.isPaused(item.day) { continue }
                if item.kind != 0, log.isDone(prayer, on: item.day) { continue }
                let content = reminderContent(day: item.day, prayer: item.prayer)
                if item.kind == 0 {
                    content.title = "\(prayer.name) starts"
                } else {
                    content.title = item.due == item.boundary ? "\(prayer.name) ends" : "\(prayer.name) ends soon"
                }
                let formatter = DateFormatter()
                formatter.timeZone = city.timeZone
                formatter.timeStyle = .short
                content.body = "\(formatter.string(from: boundary)) · \(city.name)"
                content.sound = .default

                let components = utc.dateComponents([.timeZone, .year, .month, .day, .hour, .minute, .second], from: due)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let identifier = "prayer-\(item.prayer)-\(item.kind)-\(item.due)"
                requests.append((UNNotificationRequest(identifier: identifier, content: content, trigger: trigger), due))
            }

            if preferences.tahajjud, preferences.tahajjudReminder {
                let schedule = PrayerCore.cache(now: Date(), preferences: preferences, city: city)
                for (day, due) in Tahajjud.starts(in: schedule, night: preferences.night) where due > Date() {
                    if log.isPaused(day) { continue }
                    let content = reminderContent(day: day, prayer: NotificationPresenter.tahajjud)
                    content.title = "Tahajjud"
                    content.body = "The last third of the night has begun · \(city.name)"
                    content.sound = .default
                    let components = utc.dateComponents([.timeZone, .year, .month, .day, .hour, .minute, .second], from: due)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                    requests.append((UNNotificationRequest(identifier: "prayer-t-\(Int(due.timeIntervalSince1970))", content: content, trigger: trigger), due))
                }
                requests.sort { $0.1 < $1.1 }
            }

            let desired = Set(requests.map { $0.0.identifier })
            center.removePendingNotificationRequests(withIdentifiers: prayerIDs.filter { !desired.contains($0) })
            for (request, due) in requests where due > Date() {
                try await center.add(request)
            }
            status = requests.last.map { .scheduled($0.1) } ?? .noTimes
        } catch {
            status = .failed
        }
    }
}
