#ifndef ANTH_POSIX_PROCESS_CATS
#define ANTH_POSIX_PROCESS_CATS

#include <stdlib.h>
#include <time.h>
#include <unistd.h>

static inline long anth_now_ns(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (long)ts.tv_sec * 1000000000L + (long)ts.tv_nsec;
}

#endif
