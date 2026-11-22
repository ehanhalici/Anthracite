#ifndef ANTHRACITE_AIRLOCK_CATS
#define ANTHRACITE_AIRLOCK_CATS

#include <stdio.h>
#include <stdlib.h>
#include <limits.h>

/* Runtime half of the airlock: the static claim (nat) is only trusted
   because this check runs first. A violation is a program bug, so fail fast. */
static inline int anth_airlock_nat(int n)
{
  if (n < 0) {
    fprintf(stderr, "event=airlock_nat status=failed value=%d\n", n);
    abort();
  }
  return n;
}

static inline int anth_airlock_pos(int n)
{
  if (n < 1) {
    fprintf(stderr, "event=airlock_pos status=failed value=%d\n", n);
    abort();
  }
  return n;
}

static inline int anth_airlock_below(int i, int cap)
{
  if (i < 0 || i >= cap) {
    fprintf(stderr, "event=airlock_below status=failed i=%d cap=%d\n", i, cap);
    abort();
  }
  return i;
}

static inline int anth_airlock_word(int i, int cap)
{
  if (i < 0 || cap < 4 || i > (cap - 4) / 4) {
    fprintf(stderr, "event=airlock_word status=failed i=%d cap=%d\n", i, cap);
    abort();
  }
  return i;
}

static inline int anth_airlock_span(int lo, int hi)
{
  if (lo > hi || (lo < 0 && hi > INT_MAX + lo)) {
    fprintf(stderr, "event=airlock_span status=failed lo=%d hi=%d\n", lo, hi);
    abort();
  }
  return hi - lo;
}

/* The only way out of an exhausted budget. _Noreturn is what makes the
   polymorphic ATS primitives (anth_die_box{a}(): a, anth_die_drop) sound: no
   call ever produces the value its type claims. */
static inline _Noreturn void anth_die_abort(void)
{
  fprintf(stderr, "event=recursion_fuel status=failed\n");
  abort();
}

static inline int anth_airlock_i32(long long value)
{
  if (value < INT_MIN || value > INT_MAX) {
    fprintf(stderr, "event=airlock_i32 status=failed value=%lld\n", value);
    abort();
  }
  return (int)value;
}

/* Checked signed arithmetic. ATS reasons over mathematical integers, so a
   wrapped result would void every proof built on it; C makes signed overflow
   undefined. checked_int.cats (preloaded into every translation unit) points
   the prelude's int/lint/llint operations at these. The failure line is
   `event=int_overflow status=failed op=<name> a=<x> b=<y>`, then abort(). */
static inline void anth_int_fail(const char *op, long long a, long long b)
{
  fprintf(stderr, "event=int_overflow status=failed op=%s a=%lld b=%lld\n", op, a, b);
  abort();
}

#define ANTH_CHECKED_INT_KIND(T, SUF, TMIN) \
static inline T anth_checked_add_##SUF(T a, T b) \
{ T r; if (__builtin_add_overflow(a, b, &r)) anth_int_fail("add", a, b); return r; } \
static inline T anth_checked_sub_##SUF(T a, T b) \
{ T r; if (__builtin_sub_overflow(a, b, &r)) anth_int_fail("sub", a, b); return r; } \
static inline T anth_checked_mul_##SUF(T a, T b) \
{ T r; if (__builtin_mul_overflow(a, b, &r)) anth_int_fail("mul", a, b); return r; } \
static inline T anth_checked_div_##SUF(T a, T b) \
{ if (b == 0 || (a == TMIN && b == -1)) anth_int_fail("div", a, b); return a / b; } \
static inline T anth_checked_mod_##SUF(T a, T b) \
{ if (b == 0 || (a == TMIN && b == -1)) anth_int_fail("mod", a, b); return a % b; } \
static inline T anth_checked_neg_##SUF(T a) \
{ if (a == TMIN) anth_int_fail("neg", a, 0); return -a; } \
static inline T anth_checked_abs_##SUF(T a) \
{ if (a == TMIN) anth_int_fail("abs", a, 0); return a >= 0 ? a : -a; } \
static inline T anth_checked_succ_##SUF(T a) \
{ T r; if (__builtin_add_overflow(a, (T)1, &r)) anth_int_fail("succ", a, 1); return r; } \
static inline T anth_checked_pred_##SUF(T a) \
{ T r; if (__builtin_sub_overflow(a, (T)1, &r)) anth_int_fail("pred", a, 1); return r; }

ANTH_CHECKED_INT_KIND(int, int, INT_MIN)
ANTH_CHECKED_INT_KIND(long, lint, LONG_MIN)
ANTH_CHECKED_INT_KIND(long long, llint, LLONG_MIN)

#define anth_die_void(...) (anth_die_abort())
#define anth_die_int(...) (anth_die_abort(), 0)
#define anth_die_bool(...) (anth_die_abort(), 0)
#define anth_die_dbl(...) (anth_die_abort(), 0.0)
#define anth_die_box(...) (anth_die_abort(), (void *)0)
#define anth_airlock_int(x) (x)

#endif
