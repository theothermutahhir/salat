import Foundation

/// Calls into the Odin core, which is linked into the iPhone and iPad app only.
enum PrayerCore {
    static func windows(for date: Date, preferences: Preferences, city: City) -> [PrayerWindow] {
        raw(for: date, preferences: preferences, city: city).map { prayer, window in
            PrayerWindow(prayer: prayer, start: instant(window.start), end: instant(window.end))
        }
    }

    /// Yesterday through the next two weeks, for the widget and the Watch.
    static func cache(now: Date, preferences: Preferences, city: City) -> ScheduleCache {
        let calendar = Clock.calendar(in: city.timeZone)
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? now
        let days = (-1...14).map { offset -> [Int64] in
            let date = calendar.date(byAdding: .day, value: offset, to: noon) ?? noon
            return raw(for: date, preferences: preferences, city: city).flatMap { [$0.1.start, $0.1.end] }
        }
        return ScheduleCache(city: city.name, zone: city.zone,
                             firstDay: Clock.civilDay(at: now, in: city.timeZone) - 1, days: days)
    }

    static func reminders(after date: Date, preferences: Preferences, city: City) -> [SalatReminder] {
        var config = configuration(for: date, preferences: preferences, city: city)
        var reminders = Array(repeating: SalatReminder(), count: 60)
        let count = reminders.withUnsafeMutableBufferPointer { output in
            salat_reminders(Clock.civilDay(at: date, in: city.timeZone), &config, Int64(date.timeIntervalSince1970) + 1,
                            preferences.starts ? 1 : 0, preferences.ends ? 1 : 0,
                            Int32(preferences.endLead), output.baseAddress!, Int32(output.count))
        }
        return Array(reminders.prefix(Int(count)))
    }

    private static func raw(for date: Date, preferences: Preferences, city: City) -> [(Prayer, SalatWindow)] {
        var config = configuration(for: date, preferences: preferences, city: city)
        var windows = Array(repeating: SalatWindow(), count: Prayer.allCases.count)
        windows.withUnsafeMutableBufferPointer {
            salat_windows(Clock.civilDay(at: date, in: city.timeZone), &config, $0.baseAddress!)
        }
        return Array(zip(Prayer.allCases, windows))
    }

    private static func configuration(for date: Date, preferences: Preferences, city: City) -> SalatSettings {
        SalatSettings(latitude: city.latitude, longitude: city.longitude,
                      method: preferences.method.rawValue, asr: preferences.asr.rawValue,
                      high_latitude: preferences.highLatitude.rawValue, isha_end: preferences.ishaEnd.rawValue,
                      utc_offset_minutes: Int32(city.timeZone.secondsFromGMT(for: date) / 60))
    }

    private static func instant(_ seconds: Int64) -> Date? {
        seconds == .min ? nil : Date(timeIntervalSince1970: Double(seconds))
    }
}
