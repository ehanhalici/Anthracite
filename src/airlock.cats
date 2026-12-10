#ifndef ANTHRACITE_AIRLOCK_CATS
#define ANTHRACITE_AIRLOCK_CATS

#include <stdio.h>
#include <stdlib.h>
#include <limits.h>

/* c_int_is_32_bits (tools/lint/tcb.toml): proven arithmetic (foundation/arith.sats) bounds its
   results by I32_MIN..I32_MAX = -2^31..2^31-1 and lowers to the prelude's unchecked int32
   instructions (airlock.sats), which take and return atstype_int32. The build stops here
   unless a C int is exactly that type. __extension__ keeps -std=gnu99 -pedantic quiet. */
__extension__ _Static_assert(sizeof(int) == 4, "c_int_is_32_bits: sizeof(int) == 4");
__extension__ _Static_assert(INT_MAX == 2147483647, "c_int_is_32_bits: INT_MAX == 2^31-1");
__extension__ _Static_assert(INT_MIN == -INT_MAX - 1, "c_int_is_32_bits: two's complement INT_MIN");
__extension__ _Static_assert(sizeof(atstype_int32) == sizeof(int), "c_int_is_32_bits: atstype_int32 is 4 bytes");
__extension__ _Static_assert(_Generic((atstype_int32)0, int: 1, default: 0), "c_int_is_32_bits: atstype_int32 is int");

/* c_long_long_is_64_bits (tools/lint/tcb.toml): document coordinates (foundation/doc_pixel.sats)
   are llint values bounded by 2^60 whose proven arithmetic lowers to the prelude's unchecked int64
   instructions (airlock.sats: llint_add, llint_sub, llint_mul, llint_ndiv, llint_nmod), which take
   and return atstype_int64. The build stops here unless a C long long is that same range. */
__extension__ _Static_assert(sizeof(long long) == 8 && LLONG_MAX == 9223372036854775807LL && LLONG_MIN == -LLONG_MAX - 1 && sizeof(atstype_int64) == sizeof(long long) && (atstype_int64)LLONG_MAX == LLONG_MAX && (atstype_int64)-1 < 0, "c_long_long_is_64_bits: long long and atstype_int64 are the 64-bit two's-complement range");

/* little_endian_host (tools/lint/tcb.toml): bufn_get32 reads a table word with one native load
   (mem_i32 -> anth_mem_i32) while bufn_set32 and the table writers store it little-endian byte
   by byte, and the generated .bin tables are little-endian. The build stops here on a host
   whose byte order differs. */
__extension__ _Static_assert(__BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__, "little_endian_host: __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__");

/* Runtime half of the airlock: the static claim (pos) is only trusted
   because this check runs first. A violation is a program bug, so fail fast. */
static inline int anth_airlock_pos(int n)
{
  if (n < 1) {
    fprintf(stderr, "event=airlock_pos status=failed value=%d\n", n);
    abort();
  }
  return n;
}

/* c_long_long_is_64_bits (tools/lint/tcb.toml): the narrowing of a document coordinate to an int,
   bound as int_of_llint in airlock.sats. Its ATS type admits only a value the caller has proven
   to lie within INT_MIN..INT_MAX (I32_MIN..I32_MAX), so the conversion keeps the value; the
   function checks nothing and has no failure path. The prelude declares no C for an indexed
   llint -> int conversion, and its untyped macro cannot be checked by tools/lint/c_bindings.py. */
static inline int anth_int_of_llint(long long v) { return (int)v; }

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
