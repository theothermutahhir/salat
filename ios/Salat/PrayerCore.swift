import Foundation

struct City: Codable, Equatable, Identifiable {
    let name: String
    let region: String
    let latitude: Double
    let longitude: Double
    let zone: String

    var id: String { "\(latitude)/\(longitude)/\(zone)" }
    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .gmt }
}

protocol PrayerChoice: CaseIterable, Hashable, Codable, RawRepresentable where RawValue == Int32 {
    var label: String { get }
}

enum CalculationMethod: Int32, PrayerChoice {
    case worldLeague, isna, egyptian, karachi, jafari, tehran

    var label: String {
        switch self {
        case .worldLeague: "Muslim World League"
        case .isna: "ISNA (North America)"
        case .egyptian: "Egyptian General Authority"
        case .karachi: "University of Islamic Sciences, Karachi"
        case .jafari: "Jaʿfari (Leva Institute, Qom)"
        case .tehran: "Institute of Geophysics, Tehran"
        }
    }
}

enum AsrConvention: Int32, PrayerChoice {
    case standard, hanafi

    var label: String {
        switch self {
        case .standard: "Standard"
        case .hanafi: "Hanafi"
        }
    }
}

enum HighLatitudeRule: Int32, PrayerChoice {
    case angle, seventh, middle, none

    var label: String {
        switch self {
        case .angle: "Angle-based"
        case .seventh: "One-seventh of the night"
        case .middle: "Middle of the night"
        case .none: "None"
        }
    }
}

enum IshaEnd: Int32, PrayerChoice {
    case fajrMidpoint, sunriseMidpoint, nextFajr

    var label: String {
        switch self {
        case .fajrMidpoint: "Midpoint from sunset to Fajr"
        case .sunriseMidpoint: "Midpoint from sunset to sunrise"
        case .nextFajr: "Next Fajr"
        }
    }
}

struct Preferences: Codable, Equatable {
    var city: City?
    var method = CalculationMethod.worldLeague
    var asr = AsrConvention.standard
    var highLatitude = HighLatitudeRule.angle
    var ishaEnd = IshaEnd.fajrMidpoint
    var starts = false
    var ends = false
    var endLead = 0

    var wantsReminders: Bool { city != nil && (starts || ends) }
}

enum Prayer: Int32, CaseIterable, Identifiable {
    case fajr, dhuhr, asr, maghrib, isha

    var id: Int32 { rawValue }
    var name: String {
        switch self {
        case .fajr: "Fajr"
        case .dhuhr: "Dhuhr"
        case .asr: "Asr"
        case .maghrib: "Maghrib"
        case .isha: "Isha"
        }
    }

    var symbol: String {
        switch self {
        case .fajr: "sun.horizon"
        case .dhuhr: "sun.max"
        case .asr: "sun.min"
        case .maghrib: "sunset"
        case .isha: "moon.stars"
        }
    }
}

struct PrayerWindow: Identifiable {
    let prayer: Prayer
    let start: Date?
    let end: Date?

    var id: Prayer { prayer }

    func contains(_ date: Date) -> Bool {
        guard let start, let end else { return false }
        return start <= date && date < end
    }
}

enum PrayerCore {
    static func calendar(for city: City) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        return calendar
    }

    static func civilDay(at date: Date, city: City) -> Int32 {
        let local = date.timeIntervalSince1970 + Double(city.timeZone.secondsFromGMT(for: date))
        return Int32(floor(local / 86_400))
    }

    static func windows(for date: Date, preferences: Preferences, city: City) -> [PrayerWindow] {
        var config = configuration(for: date, preferences: preferences, city: city)
        var windows = Array(repeating: SalatWindow(), count: Prayer.allCases.count)
        windows.withUnsafeMutableBufferPointer {
            salat_windows(civilDay(at: date, city: city), &config, $0.baseAddress!)
        }
        return zip(Prayer.allCases, windows).map { prayer, window in
            PrayerWindow(prayer: prayer, start: instant(window.start), end: instant(window.end))
        }
    }

    static func reminders(after date: Date, preferences: Preferences, city: City) -> [SalatReminder] {
        var config = configuration(for: date, preferences: preferences, city: city)
        var reminders = Array(repeating: SalatReminder(), count: 60)
        let count = reminders.withUnsafeMutableBufferPointer { output in
            salat_reminders(civilDay(at: date, city: city), &config, Int64(date.timeIntervalSince1970) + 1,
                            preferences.starts ? 1 : 0, preferences.ends ? 1 : 0,
                            Int32(preferences.endLead), output.baseAddress!, Int32(output.count))
        }
        return Array(reminders.prefix(Int(count)))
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
