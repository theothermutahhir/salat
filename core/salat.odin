package salat

import "core:math"

Method :: enum i32 { World_League, ISNA, Egyptian, Karachi, Jafari, Tehran }
Asr :: enum i32 { Standard, Hanafi }
High_Latitude :: enum i32 { Angle, Seventh, Middle, None }
Isha_End :: enum i32 { Sunset_To_Fajr, Sunset_To_Sunrise, Next_Fajr }
Prayer :: enum i32 { Fajr, Dhuhr, Asr, Maghrib, Isha }
Reminder_Kind :: enum i32 { Start, End }

Settings :: struct {
    latitude, longitude: f64,
    method: Method,
    asr: Asr,
    high_latitude: High_Latitude,
    isha_end: Isha_End,
    utc_offset_minutes: i32,
}

Window :: struct { start, end: i64 }
Reminder :: struct {
    due, boundary: i64,
    prayer: Prayer,
    kind: Reminder_Kind,
}

UNAVAILABLE :: min(i64)
DAY :: 86400
TWILIGHT := [Method][3]f64 {
    .World_League = {18, 17, 0},
    .ISNA = {15, 15, 0},
    .Egyptian = {19.5, 17.5, 0},
    .Karachi = {18, 18, 0},
    .Jafari = {16, 14, 4},
    .Tehran = {17.7, 14, 4.5},
}

Solar_Event :: enum { Fajr, Sunrise, Dhuhr, Asr, Sunset, Maghrib, Isha }
Solar_Hours :: [Solar_Event]f64

// Standard solar coordinates and equation of time, adapted from Sprite's calculator.
solar_position :: proc "contextless" (julian: f64) -> (declination, equation: f64) {
    days := julian - 2451545.0
    anomaly := math.to_radians(math.mod(357.529 + 0.98560028 * days, 360))
    mean := math.mod(280.459 + 0.98564736 * days, 360)
    longitude := math.to_radians(mean + 1.915 * math.sin(anomaly) + 0.020 * math.sin(2 * anomaly))
    obliquity := math.to_radians(23.439 - 0.00000036 * days)
    right_ascension := math.to_degrees(math.atan2(math.cos(obliquity) * math.sin(longitude),
                                                  math.cos(longitude))) / 15
    declination = math.asin(math.sin(obliquity) * math.sin(longitude))
    equation = mean / 15 - right_ascension
    equation -= 24 * math.floor((equation + 12) / 24)
    return
}

hour_angle :: proc "contextless" (lat, declination, altitude: f64) -> f64 {
    ratio := (math.sin(altitude) - math.sin(lat) * math.sin(declination)) /
             (math.cos(lat) * math.cos(declination))
    if abs(ratio) > 1 {
        return math.nan_f64()
    }
    return math.to_degrees(math.acos(ratio)) / 15
}

solar_hours :: proc "contextless" (day: i32, settings: Settings) -> Solar_Hours {
    julian := 2440587.5 + f64(day) - settings.longitude / 360
    latitude := math.to_radians(settings.latitude)
    angles := TWILIGHT[settings.method]
    guesses := Solar_Hours{.Fajr = 5, .Sunrise = 6, .Dhuhr = 12, .Asr = 15,
                           .Sunset = 18, .Maghrib = 18, .Isha = 19}
    times := guesses
    for _ in 0..<2 {
        for event in Solar_Event {
            estimate := times[event]
            if math.is_nan(estimate) {
                estimate = guesses[event]
            }
            declination, equation := solar_position(julian + estimate / 24)
            noon := 12 - equation
            switch event {
            case .Fajr: times[event] = noon - hour_angle(latitude, declination, math.to_radians(-angles[0]))
            case .Sunrise: times[event] = noon - hour_angle(latitude, declination, math.to_radians(-0.833))
            case .Dhuhr: times[event] = noon + 1.0 / 60
            case .Asr:
                shadow := 1 + f64(i32(settings.asr))
                altitude := math.atan(1 / (shadow + math.tan(abs(latitude - declination))))
                times[event] = noon + hour_angle(latitude, declination, altitude)
            case .Sunset: times[event] = noon + hour_angle(latitude, declination, math.to_radians(-0.833))
            case .Maghrib:
                altitude := -angles[2] if angles[2] > 0 else -0.833
                times[event] = noon + hour_angle(latitude, declination, math.to_radians(altitude))
            case .Isha: times[event] = noon + hour_angle(latitude, declination, math.to_radians(-angles[1]))
            }
        }
    }
    night := 24 - (times[.Sunset] - times[.Sunrise])
    if settings.high_latitude != .None && !math.is_nan(night) {
        for index in 0..<2 {
            portion := angles[index] / 60
            switch settings.high_latitude {
            case .Angle:
            case .Seventh: portion = 1.0 / 7
            case .Middle: portion = 0.5
            case .None:
            }
            if index == 0 {
                earliest := times[.Sunrise] - portion * night
                if math.is_nan(times[.Fajr]) || times[.Fajr] < earliest {
                    times[.Fajr] = earliest
                }
            } else {
                latest := times[.Sunset] + portion * night
                if math.is_nan(times[.Isha]) || times[.Isha] > latest {
                    times[.Isha] = latest
                }
            }
        }
    }
    return times
}

epoch_seconds :: proc "contextless" (day: i32, longitude, hour: f64) -> i64 {
    if math.is_nan(hour) {
        return UNAVAILABLE
    }
    return i64(day) * DAY + i64(math.round((hour - longitude / 15) * 60)) * 60
}

// day is the city's civil date expressed as days since 1970-01-01.
// The output contains five windows in Prayer order, with UTC epoch seconds.
@(export)
salat_windows :: proc "c" (civil_day: i32, settings: ^Settings, output: ^[Prayer]Window) {
    value := settings^
    // Align solar noon to the registered civil date across the date line.
    day := civil_day + i32(math.round((value.longitude / 15 - f64(value.utc_offset_minutes) / 60) / 24))
    hours := solar_hours(day, value)
    tomorrow := solar_hours(day + 1, value)
    times: [Solar_Event]i64
    for event in Solar_Event {
        times[event] = epoch_seconds(day, value.longitude, hours[event])
    }
    if value.method != .Jafari && value.method != .Tehran {
        times[.Maghrib] = times[.Sunset]
    }
    if times[.Isha] <= times[.Maghrib] {
        times[.Isha] = UNAVAILABLE
    }
    dawn := tomorrow[.Sunrise] if value.isha_end == .Sunset_To_Sunrise else tomorrow[.Fajr]
    isha_end := epoch_seconds(day + 1, value.longitude, dawn)
    if value.isha_end != .Next_Fajr {
        if times[.Sunset] == UNAVAILABLE || isha_end == UNAVAILABLE {
            isha_end = UNAVAILABLE
        } else {
            isha_end = ((times[.Sunset] + isha_end) / 120) * 60
        }
    }
    output^ = {
        .Fajr = {times[.Fajr], times[.Sunrise]},
        .Dhuhr = {times[.Dhuhr], times[.Asr]},
        .Asr = {times[.Asr], times[.Sunset]},
        .Maghrib = {times[.Maghrib], times[.Isha]},
        .Isha = {times[.Isha], isha_end},
    }
    for &window in output^ {
        if window.start == UNAVAILABLE || window.end <= window.start {
            window.end = UNAVAILABLE
        }
    }
}

insert_reminder :: proc "contextless" (output: [^]Reminder, count: ^i32, capacity: i32, item: Reminder) {
    index := count^
    if index == capacity {
        if item.due >= output[index - 1].due {
            return
        }
        index -= 1
    } else {
        count^ += 1
    }
    for index > 0 && item.due < output[index - 1].due {
        output[index] = output[index - 1]
        index -= 1
    }
    output[index] = item
}

// Include yesterday so end reminders after midnight survive a schedule refresh.
@(export)
salat_reminders :: proc "c" (day: i32, settings: ^Settings, after: i64, starts, ends, lead: i32,
                            output: [^]Reminder, capacity: i32) -> i32 {
    if capacity <= 0 || (starts == 0 && ends == 0) {
        return 0
    }
    count: i32
    for date in (day - 1)..=(day + 14) {
        windows: [Prayer]Window
        salat_windows(date, settings, &windows)
        for prayer in Prayer {
            window := windows[prayer]
            if starts != 0 && window.start > after {
                insert_reminder(output, &count, capacity, {window.start, window.start, prayer, .Start})
            }
            if ends != 0 && window.end != UNAVAILABLE {
                due := window.end - i64(max(lead, 0)) * 60
                if due > after && due > window.start {
                    insert_reminder(output, &count, capacity, {due, window.end, prayer, .End})
                }
            }
        }
    }
    return count
}

// Counts are indexed by civil day, beginning at first_day. An unfinished
// current day leaves yesterday's streak intact until local midnight.
@(export)
salat_streak :: proc "c" (counts: [^]u8, length, first_day, today: i32) -> i32 {
    if length <= 0 {
        return 0
    }
    index := today - first_day
    if index < 0 || index > length {
        return 0
    }
    if index == length || counts[index] != 5 {
        index -= 1
    }
    result: i32
    for index >= 0 && counts[index] == 5 {
        result += 1
        index -= 1
    }
    return result
}
