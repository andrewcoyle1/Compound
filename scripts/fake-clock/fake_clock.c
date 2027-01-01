// A wall clock that a test can set, for running weeks of use in minutes. Loaded into a simulator process with
// DYLD_INSERT_LIBRARIES; nothing in the app links it. See docs/specs/swiftui/building.md, "A month of use".
//
// Only the time of day moves. Timers and sleeps run on the machine's own clock, as they do on a phone.
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <sys/time.h>
#include <time.h>

static _Atomic int64_t offset_ns = 0;

static int64_t real_now_ns(void) {
    struct timespec now;
    clock_gettime(CLOCK_REALTIME, &now);
    return (int64_t)now.tv_sec * 1000000000 + now.tv_nsec;
}

/// From here on it is `unix_seconds`, and the clock runs on from there.
__attribute__((visibility("default"))) void fake_clock_set(double unix_seconds) {
    atomic_store(&offset_ns, (int64_t)(unix_seconds * 1e9) - real_now_ns());
}

__attribute__((constructor)) static void start(void) {
    const char *at = getenv("FAKE_CLOCK_START");
    if (at) fake_clock_set(atof(at));
}

static int my_clock_gettime(clockid_t clock, struct timespec *out) {
    int result = clock_gettime(clock, out);
    if (result == 0 && clock == CLOCK_REALTIME) {
        int64_t ns = (int64_t)out->tv_sec * 1000000000 + out->tv_nsec + atomic_load(&offset_ns);
        out->tv_sec = ns / 1000000000;
        out->tv_nsec = ns % 1000000000;
    }
    return result;
}

static uint64_t my_clock_gettime_nsec_np(clockid_t clock) {
    uint64_t ns = clock_gettime_nsec_np(clock);
    return clock == CLOCK_REALTIME ? ns + atomic_load(&offset_ns) : ns;
}

static int my_gettimeofday(struct timeval *out, void *zone) {
    int result = gettimeofday(out, zone);
    if (result == 0 && out) {
        int64_t us = (int64_t)out->tv_sec * 1000000 + out->tv_usec + atomic_load(&offset_ns) / 1000;
        out->tv_sec = us / 1000000;
        out->tv_usec = us % 1000000;
    }
    return result;
}

static time_t my_time(time_t *out) {
    time_t now = (real_now_ns() + atomic_load(&offset_ns)) / 1000000000;
    if (out) *out = now;
    return now;
}

#define INTERPOSE(mine, theirs) \
    __attribute__((used, section("__DATA,__interpose"))) static struct { const void *a, *b; } \
    interpose_##theirs = { (const void *)&mine, (const void *)&theirs };

INTERPOSE(my_clock_gettime, clock_gettime)
INTERPOSE(my_clock_gettime_nsec_np, clock_gettime_nsec_np)
INTERPOSE(my_gettimeofday, gettimeofday)
INTERPOSE(my_time, time)
