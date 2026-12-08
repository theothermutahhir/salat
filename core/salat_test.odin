package salat

import "core:testing"

AMSTERDAM :: Settings{52.3676, 4.9041, .World_League, .Standard, .Angle, .Sunset_To_Fajr, 60}
DECEMBER_6_2026 :: 20793

@(test)
winter_amsterdam :: proc(t: ^testing.T) {
    config := AMSTERDAM
    schedule: [Prayer]Window
    salat_windows(DECEMBER_6_2026, &config, &schedule)
    expected_utc := [Prayer]i64{.Fajr = 328, .Dhuhr = 692, .Asr = 791, .Maghrib = 928, .Isha = 1046}
    for prayer in Prayer {
        window := schedule[prayer]
        minute := (window.start - i64(DECEMBER_6_2026) * DAY) / 60
        testing.expect(t, abs(minute - expected_utc[prayer]) <= 2, "Expected Amsterdam winter prayer within two minutes")
        testing.expect(t, window.start < window.end)
    }
    testing.expect_value(t, schedule[.Dhuhr].end, schedule[.Asr].start)
    testing.expect_value(t, schedule[.Asr].end, schedule[.Maghrib].start)
}

@(test)
conventions :: proc(t: ^testing.T) {
    config := AMSTERDAM
    standard, hanafi, jafari, sunrise_midpoint, next_fajr: [Prayer]Window
    salat_windows(DECEMBER_6_2026, &config, &standard)
    config.asr = .Hanafi
    salat_windows(DECEMBER_6_2026, &config, &hanafi)
    testing.expect(t, hanafi[.Asr].start > standard[.Asr].start)
    config.asr = .Standard
    config.method = .Jafari
    salat_windows(DECEMBER_6_2026, &config, &jafari)
    testing.expect(t, jafari[.Maghrib].start > jafari[.Asr].end)
    testing.expect(t, jafari[.Fajr].start > standard[.Fajr].start)
    config.isha_end = .Sunset_To_Sunrise
    salat_windows(DECEMBER_6_2026, &config, &sunrise_midpoint)
    testing.expect(t, sunrise_midpoint[.Isha].end > jafari[.Isha].end)
    config.isha_end = .Next_Fajr
    salat_windows(DECEMBER_6_2026, &config, &next_fajr)
    testing.expect(t, next_fajr[.Isha].end > sunrise_midpoint[.Isha].end)
}

@(test)
summer_high_latitude :: proc(t: ^testing.T) {
    config := AMSTERDAM
    day: i32 = DECEMBER_6_2026 - 168
    schedule: [Prayer]Window
    salat_windows(day, &config, &schedule)
    testing.expect(t, schedule[.Fajr].start != UNAVAILABLE)
    testing.expect(t, schedule[.Isha].start != UNAVAILABLE)
    config.high_latitude = .None
    salat_windows(day, &config, &schedule)
    testing.expect_value(t, schedule[.Fajr].start, UNAVAILABLE)
    testing.expect_value(t, schedule[.Isha].start, UNAVAILABLE)
    config.latitude = 69.65 // Tromsø during midnight sun.
    config.high_latitude = .Angle
    salat_windows(day, &config, &schedule)
    testing.expect_value(t, schedule[.Maghrib].start, UNAVAILABLE)
    testing.expect(t, schedule[.Dhuhr].start != UNAVAILABLE)
}

@(test)
date_line :: proc(t: ^testing.T) {
    apia := Settings{-13.83, -171.76, .World_League, .Standard, .Angle, .Sunset_To_Fajr, 780}
    schedule: [Prayer]Window
    salat_windows(DECEMBER_6_2026, &apia, &schedule)
    local_fajr := schedule[.Fajr].start + i64(apia.utc_offset_minutes) * 60
    testing.expect_value(t, local_fajr / DAY, i64(DECEMBER_6_2026))
}

@(test)
reminder_queue :: proc(t: ^testing.T) {
    config := AMSTERDAM
    config.isha_end = .Next_Fajr
    output: [60]Reminder
    after := i64(DECEMBER_6_2026) * DAY
    count := salat_reminders(DECEMBER_6_2026, &config, after, 1, 1, 20, raw_data(output[:]), len(output))
    testing.expect_value(t, count, 60)
    testing.expect_value(t, output[0].prayer, Prayer.Isha)
    testing.expect_value(t, output[0].kind, Reminder_Kind.End)
    for reminder, index in output[:count] {
        testing.expect(t, reminder.due > after)
        if index > 0 {
            testing.expect(t, reminder.due >= output[index - 1].due)
        }
        offset := i64(1200) if reminder.kind == .End else 0
        testing.expect_value(t, reminder.boundary - reminder.due, offset)
    }
    count = salat_reminders(DECEMBER_6_2026, &config, after, 0, 0, 0, raw_data(output[:]), len(output))
    testing.expect_value(t, count, 0)
}

@(test)
completion_streak :: proc(t: ^testing.T) {
    counts := [5]u8{5, 5, 2, 5, 0}
    testing.expect_value(t, salat_streak(raw_data(counts[:]), 5, 100, 101), 2)
    testing.expect_value(t, salat_streak(raw_data(counts[:]), 5, 100, 102), 2)
    testing.expect_value(t, salat_streak(raw_data(counts[:]), 5, 100, 103), 1)
    testing.expect_value(t, salat_streak(raw_data(counts[:]), 5, 100, 104), 1)
    testing.expect_value(t, salat_streak(raw_data(counts[:]), 5, 100, 105), 0)
}
