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
    /// Show the tahajjud window, and optionally remind when it opens.
    var tahajjud = false
    var tahajjudReminder = false
    var night = NightSpan.toFajr

    var wantsReminders: Bool { city != nil && (starts || ends || (tahajjud && tahajjudReminder)) }

    init(city: City? = nil) { self.city = city }

    /// Settings saved by an earlier version lack the newer fields; those keep their defaults.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        city = try values.decodeIfPresent(City.self, forKey: .city)
        method = try values.decodeIfPresent(CalculationMethod.self, forKey: .method) ?? method
        asr = try values.decodeIfPresent(AsrConvention.self, forKey: .asr) ?? asr
        highLatitude = try values.decodeIfPresent(HighLatitudeRule.self, forKey: .highLatitude) ?? highLatitude
        ishaEnd = try values.decodeIfPresent(IshaEnd.self, forKey: .ishaEnd) ?? ishaEnd
        starts = try values.decodeIfPresent(Bool.self, forKey: .starts) ?? starts
        ends = try values.decodeIfPresent(Bool.self, forKey: .ends) ?? ends
        endLead = try values.decodeIfPresent(Int.self, forKey: .endLead) ?? endLead
        tahajjud = try values.decodeIfPresent(Bool.self, forKey: .tahajjud) ?? tahajjud
        tahajjudReminder = try values.decodeIfPresent(Bool.self, forKey: .tahajjudReminder) ?? tahajjudReminder
        night = try values.decodeIfPresent(NightSpan.self, forKey: .night) ?? night
    }
}

/// How the night is measured when it is divided into thirds.
enum NightSpan: Int32, PrayerChoice {
    /// From sunset to Fajr: the common convention.
    case toFajr
    case toSunrise

    var label: String {
        switch self {
        case .toFajr: "Fajr"
        case .toSunrise: "Sunrise"
        }
    }
}

/// The last third of the night: the preferred time for tahajjud. It can be
/// prayed any time after Isha; this is a recommendation, not a deadline.
struct Tahajjud: Equatable {
    /// The day of the Fajr this night ends at.
    let day: Int32
    let start: Date
    /// Fajr, when the time for it is over.
    let end: Date

    /// The night that ended at today's Fajr, kept through the day so its tick stays
    /// visible and can still be changed. From sunset on, it is the coming night.
    init?(now: Date, schedule: ScheduleCache, night: NightSpan) {
        let today = Clock.civilDay(at: now, in: schedule.timeZone)
        for day in [today, today + 1] {
            guard let evening = schedule.windows(on: day - 1), let morning = schedule.windows(on: day),
                  let sunset = evening[Int(Prayer.maghrib.rawValue)].start,
                  let fajr = morning[Int(Prayer.fajr.rawValue)].start,
                  let nextSunset = morning[Int(Prayer.maghrib.rawValue)].start, nextSunset > now else { continue }
            let close = night == .toSunrise ? (morning[Int(Prayer.fajr.rawValue)].end ?? fajr) : fajr
            self.day = day
            start = min(sunset.addingTimeInterval(close.timeIntervalSince(sunset) * 2 / 3), fajr)
            end = fajr
            return
        }
        return nil
    }

    /// Every night the schedule covers, for reminders.
    static func starts(in schedule: ScheduleCache, night: NightSpan) -> [Date] {
        (0..<Int32(schedule.days.count)).compactMap { offset in
            let day = schedule.firstDay + offset
            guard let evening = schedule.windows(on: day - 1), let morning = schedule.windows(on: day),
                  let sunset = evening[Int(Prayer.maghrib.rawValue)].start,
                  let fajr = morning[Int(Prayer.fajr.rawValue)].start else { return nil }
            let close = night == .toSunrise ? (morning[Int(Prayer.fajr.rawValue)].end ?? fajr) : fajr
            return min(sunset.addingTimeInterval(close.timeIntervalSince(sunset) * 2 / 3), fajr)
        }
    }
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
    struct ID: Hashable {
        let day: Int32
        let prayer: Prayer
    }

    let day: Int32
    let window: PrayerWindow
    var id: ID { ID(day: day, prayer: window.prayer) }
    var position: Int { PrayerLog.position(window.prayer, on: day) }
}

/// Where a moment falls in the schedule.
struct Moment {
    let day: Int32
    let today: [PrayerWindow]
    /// The open prayer window, which can still be yesterday's Isha after midnight.
    let current: Slot?
    let next: Slot?
    /// Position of the last prayer whose window has closed, and of the last one that has opened.
    let lastEnded: Int
    let latestStarted: Int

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
        let known = before + today.map { Slot(day: day, window: $0) }
        let fallback = PrayerLog.position(.maghrib, on: day - 1)
        lastEnded = known.filter { ($0.window.end ?? $0.window.start ?? .distantFuture) <= now }.map(\.position).max() ?? fallback
        latestStarted = max(lastEnded, known.filter { ($0.window.start ?? .distantFuture) <= now }.map(\.position).max() ?? fallback)
    }

    /// The times at which the picture changes, for widget timelines.
    func boundaries(after now: Date) -> [Date] {
        today.flatMap { [$0.start, $0.end] }.compactMap { $0 }.filter { $0 > now }.sorted()
    }
}

/// What is recorded for one prayer on one day.
enum Mark: UInt16 {
    /// Nothing recorded. Once the window has passed, this is a missed prayer.
    case none
    /// Marked while its window was open.
    case prayed
    /// Made up later (qaza).
    case madeUp
    /// Prayed, but not logged at the time. Set when clearing days in bulk.
    case cleared

    var isDone: Bool { self != .none }
}

/// A stretch of days when prayers are not expected. Nothing in it counts as
/// missed and no reminders are sent.
struct Pause: Codable, Equatable {
    var from: Int32
    /// The last paused day.
    var until: Int32

    func contains(_ day: Int32) -> Bool { from <= day && day <= until }
}

/// The record of every prayer, by civil day. Two bits per prayer.
struct PrayerLog: Equatable {
    var days: [Int32: UInt16] = [:]
    var pauses: [Pause] = []

    func isPaused(_ day: Int32) -> Bool { pauses.contains { $0.contains(day) } }

    /// The pause covering this day, if any.
    func pause(on day: Int32) -> Pause? { pauses.first { $0.contains(day) } }

    /// Prayers are numbered in order across days, five a day.
    static func position(_ prayer: Prayer, on day: Int32) -> Int { Int(day) * 5 + Int(prayer.rawValue) }

    func mark(_ prayer: Prayer, on day: Int32) -> Mark {
        Mark(rawValue: ((days[day] ?? 0) >> (UInt16(prayer.rawValue) * 2)) & 3) ?? .none
    }

    func isDone(_ prayer: Prayer, on day: Int32) -> Bool { mark(prayer, on: day).isDone }

    mutating func set(_ mark: Mark, _ prayer: Prayer, on day: Int32) {
        let shift = UInt16(prayer.rawValue) * 2
        let value = ((days[day] ?? 0) & ~(3 << shift)) | (mark.rawValue << shift)
        days[day] = value == 0 ? nil : value
    }

    /// One bit per prayer that is done in any way.
    func mask(on day: Int32) -> UInt8 {
        Prayer.allCases.reduce(0) { isDone($1, on: day) ? $0 | $1.bit : $0 }
    }

    func count(on day: Int32) -> Int { mask(on: day).nonzeroBitCount }

    private func isDone(at position: Int) -> Bool {
        guard let prayer = Prayer(rawValue: Int32(position % 5)) else { return false }
        return isDone(prayer, on: Int32(position / 5))
    }

    /// Prayers in a row up to now. A prayer whose window is still open does not
    /// break the run, and counts once it is marked.
    func run(lastEnded: Int, latestStarted: Int) -> Int {
        var result = 0
        if latestStarted > lastEnded {
            for position in (lastEnded + 1)...latestStarted where isDone(at: position) { result += 1 }
        }
        // Paused days are stepped over: they neither add to the run nor end it.
        var position = lastEnded
        while position >= 0 {
            if isDone(at: position) { result += 1 } else if !isPaused(Int32(position / 5)) { break }
            position -= 1
        }
        return result
    }

    /// Done and due prayers over the seven days ending today, counting from the first day of use.
    func week(today: Int32, since: Int32, latestStarted: Int) -> (done: Int, due: Int) {
        var done = 0, due = 0
        for day in max(since, today - 6)...max(since, today) {
            for prayer in Prayer.allCases where Self.position(prayer, on: day) <= latestStarted {
                let prayed = isDone(prayer, on: day)
                if prayed { done += 1 }
                if prayed || !isPaused(day) { due += 1 }
            }
        }
        return (done, due)
    }

    /// The prayer marked most often over the last four weeks, once there is something to go on.
    func steadiest(today: Int32) -> Prayer? {
        let counts = Prayer.allCases.map { prayer in
            (prayer, ((today - 27)...today).filter { isDone(prayer, on: $0) }.count)
        }
        guard let best = counts.max(by: { $0.1 < $1.1 }), best.1 >= 3 else { return nil }
        return best.0
    }

    /// Prayers whose window has passed with nothing recorded, oldest first.
    func missed(since: Int32, lastEnded: Int) -> [Slot.ID] {
        guard lastEnded >= 0 else { return [] }
        var result: [Slot.ID] = []
        let end = Int32(lastEnded / 5)
        guard since <= end else { return [] }
        for day in since...end where !isPaused(day) {
            for prayer in Prayer.allCases where Self.position(prayer, on: day) <= lastEnded && !isDone(prayer, on: day) {
                result.append(Slot.ID(day: day, prayer: prayer))
            }
        }
        return result
    }
}
