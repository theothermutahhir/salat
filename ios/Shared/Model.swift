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

enum Prayer: Int32, CaseIterable, Identifiable, Codable {
    case fajr, dhuhr, asr, maghrib, isha

    var id: Int32 { rawValue }
    var bit: UInt8 { 1 << UInt8(rawValue) }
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

struct PrayerWindow: Identifiable, Equatable {
    let prayer: Prayer
    let start: Date?
    let end: Date?

    var id: Prayer { prayer }

    func contains(_ date: Date) -> Bool {
        guard let start, let end else { return false }
        return start <= date && date < end
    }
}

enum Clock {
    /// The civil date in a time zone, as days since 1970-01-01.
    static func civilDay(at date: Date, in zone: TimeZone) -> Int32 {
        let local = date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))
        return Int32(floor(local / 86_400))
    }

    static func calendar(in zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    static func time(_ date: Date, in zone: TimeZone) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = zone
        return date.formatted(style)
    }

    /// "1 h 12 min", rounded up to the minute so it never reads "0 min" early.
    static func remaining(from now: Date, to end: Date) -> String {
        let minutes = max(1, Int(ceil(end.timeIntervalSince(now) / 60)))
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

/// Prayer windows for a run of days, worked out on the iPhone or iPad and
/// shared with the widget and the Watch, which cannot run the calculation.
struct ScheduleCache: Codable, Equatable {
    static let unavailable = Int64.min

    var city: String
    var zone: String
    var firstDay: Int32
    /// Ten values a day: start and end of each prayer, in Unix seconds.
    var days: [[Int64]]

    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .gmt }

    func windows(on day: Int32) -> [PrayerWindow]? {
        let index = Int(day - firstDay)
        guard days.indices.contains(index), days[index].count == 10 else { return nil }
        let values = days[index]
        return Prayer.allCases.enumerated().map { offset, prayer in
            PrayerWindow(prayer: prayer, start: Self.date(values[offset * 2]), end: Self.date(values[offset * 2 + 1]))
        }
    }

    private static func date(_ seconds: Int64) -> Date? {
        seconds == unavailable ? nil : Date(timeIntervalSince1970: Double(seconds))
    }
}

/// One prayer on one civil day.
struct Slot: Equatable, Identifiable {
    let day: Int32
    let window: PrayerWindow
    var id: String { "\(day)-\(window.prayer.rawValue)" }
}

/// Where a moment falls in the schedule.
struct Moment {
    let day: Int32
    let today: [PrayerWindow]
    /// The open prayer window, which can still be yesterday's Isha after midnight.
    let current: Slot?
    let next: Slot?

    init?(now: Date, schedule: ScheduleCache) {
        let day = Clock.civilDay(at: now, in: schedule.timeZone)
        guard let today = schedule.windows(on: day) else { return nil }
        let before = (schedule.windows(on: day - 1) ?? []).map { Slot(day: day - 1, window: $0) }
        let after = (schedule.windows(on: day + 1) ?? []).map { Slot(day: day + 1, window: $0) }
        let slots = before + today.map { Slot(day: day, window: $0) } + after
        self.day = day
        self.today = today
        current = slots.last { $0.window.contains(now) }
        next = slots.first { ($0.window.start ?? .distantPast) > now }
    }

    /// The times at which the picture changes, for widget timelines.
    func boundaries(after now: Date) -> [Date] {
        today.flatMap { [$0.start, $0.end] }.compactMap { $0 }.filter { $0 > now }.sorted()
    }
}

/// Which prayers were marked done, by civil day. One bit per prayer.
struct Completions: Equatable {
    var masks: [Int32: UInt8] = [:]

    func isDone(_ prayer: Prayer, on day: Int32) -> Bool {
        (masks[day] ?? 0) & prayer.bit != 0
    }

    func count(on day: Int32) -> Int {
        (masks[day] ?? 0).nonzeroBitCount
    }

    var total: Int { masks.values.reduce(0) { $0 + $1.nonzeroBitCount } }

    mutating func toggle(_ prayer: Prayer, on day: Int32) {
        let value = (masks[day] ?? 0) ^ prayer.bit
        masks[day] = value == 0 ? nil : value
    }

    /// Days in a row with all five. An unfinished today keeps yesterday's
    /// streak until midnight.
    func streak(today: Int32) -> Int {
        var day = masks[today] == 31 ? today : today - 1
        var result = 0
        while masks[day] == 31 {
            result += 1
            day -= 1
        }
        return result
    }
}
