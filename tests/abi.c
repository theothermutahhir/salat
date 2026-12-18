#include "salat.h"
#include <assert.h>

int main(void) {
    SalatSettings settings = {
        .latitude = 52.3676,
        .longitude = 4.9041,
        .utc_offset_minutes = 60,
    };
    int32_t day = 20793;
    int64_t midnight = (int64_t)day * 86400;
    SalatWindow windows[5];
    salat_windows(day, &settings, windows);
    assert(windows[0].start == midnight + 329 * 60);
    assert(windows[1].end == windows[2].start);
    assert(windows[2].end == windows[3].start);

    SalatReminder reminders[2];
    assert(salat_reminders(day, &settings, midnight, 1, 1, 0, reminders, 2) == 2);
    assert(reminders[0].prayer == 0 && reminders[0].kind == 0);
    assert(reminders[0].due == windows[0].start);
    assert(reminders[1].prayer == 0 && reminders[1].kind == 1);
    assert(reminders[1].due == windows[0].end);
    assert(reminders[0].day == day && reminders[1].day == day);
}
