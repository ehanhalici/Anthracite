#ifndef ANTH_CSTR_CATS
#define ANTH_CSTR_CATS

#include <string.h>
#include <math.h>

static inline int anth_str_byte(const char *s, int i) {
  int k;
  if (!s || i < 0) return 0;
  for (k = 0; k < i; k++) if (!s[k]) return 0;
  if (!s[i]) return 0;
  return (unsigned char)s[i];
}
static inline void *anth_str_ptr(const char *s) { return (void *)(s ? s : ""); }

static inline double anth_i2d(int i) { return (double)i; }
static inline int anth_d2i(double d) {
  if (d >= 2147483647.0) return 2147483647;
  if (d <= -2147483648.0) return (int)(-2147483647 - 1);
  return (int)d;
}

#endif
