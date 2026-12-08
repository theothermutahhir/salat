#ifndef SALAT_CORE_H
#define SALAT_CORE_H

#include <stdint.h>

typedef struct {
    double latitude;
    double longitude;
    int32_t method;
    int32_t asr;
    int32_t high_latitude;
    int32_t isha_end;
    int32_t utc_offset_minutes;
} SalatSettings;

typedef struct {
    int64_t start;
    int64_t end;
} SalatWindow;

typedef struct {
    int64_t due;
    int64_t boundary;
    int32_t prayer;
    int32_t kind;
} SalatReminder;

// Output has five elements ordered Fajr, Dhuhr, Asr, Maghrib, Isha.
// INT64_MIN marks an unavailable timestamp.
void salat_windows(int32_t day, const SalatSettings *settings, SalatWindow output[5]);

// Writes at most capacity upcoming reminders in chronological order.
// Kind 0 is a start alert, kind 1 is an end alert.
int32_t salat_reminders(int32_t day, const SalatSettings *settings, int64_t after,
                        int32_t starts, int32_t ends, int32_t lead,
                        SalatReminder *output, int32_t capacity);

int32_t salat_streak(const uint8_t *counts, int32_t length, int32_t first_day, int32_t today);

#endif
