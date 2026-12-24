#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"
#include "foundation/checked_ix.hats"

staload "foundation/arith.sats"
staload "os_win/base/numbers.sats"

(* v told again as the sum of the powers of two in it, from step down: sum is what was found of it, left the
   rest. same is step as the count has it. *)
fun told_from{p,s:nat | s + 2 * p <= WHOLE_MAX} .<p>. (
    left: ullint,
    same: ullint,
    step: llint(p),
    sum: llint(s)
):<> [r:nat | r <= WHOLE_MAX] llint(r) =
    if step = 0LL then
        sum
    else let
        prval () = quotient_le{p,2}()
        prval () = quotient_mul_le{p}{2}()
        val half = g0uint_lsr_ullint(same, 1)
    in
        if g0uint_gte_ullint(left, same) then
            told_from(g0uint_sub_ullint(left, same), half, step / 2LL, sum + step)
        else
            told_from(left, half, step / 2LL, sum)
    end

implement whole_number(v) =
    if g0uint_gte_ullint(v, 4611686018427387904ULL) then
        4611686018427387904LL
    else
        told_from(v, 2305843009213693952ULL, 2305843009213693952LL, 0LL)

(* The int with the same 32 bits is below 0 for a word from 2^31 on. *)
implement word_number(v) = let
    val same = llint_of_any_int(int_word(g0uint2int_uint_int(v)))
in
    if same < 0LL then same + 4294967296LL else same
end

(* The whole seconds whose nanoseconds 64 bits hold with a last part of one. *)
stadef SECONDS_MAX = 9223372035

macdef SECONDS_MAX = 9223372035LL
macdef NANOS = 1000000000LL

(* The nanoseconds of part ticks, less than a second of them. A clock of more than 2^33 ticks a second, which none is, tells the
   seconds alone. *)
fn part_as_nanoseconds{f:pos | f <= I64_MAX}{r:nat | r < f}(
    part: llint(r),
    per_second: llint(f)
):<> [n:nat | n < 1000000000] llint(n) =
    if per_second > 8589934592LL then
        0LL
    else let
        prval () = quotient_le{r * 1000000000,f}()
        val n = part * NANOS / per_second
    in
        (* always *)
        if n < NANOS then n else 0LL
    end

fn span_of{t:nat | t <= I64_MAX}{f:pos | f <= I64_MAX}(
    ticks: llint(t),
    per_second: llint(f)
):<> TimeSpan = let
    prval () = quotient_le{t,f}()
    val seconds = ticks / per_second
    val part = part_as_nanoseconds(ticks % per_second, per_second)
in
    if seconds <= SECONDS_MAX then
        seconds * NANOS + part
    else
        SECONDS_MAX * NANOS + part
end

implement ticks_as_nanoseconds(ticks, per_second) =
    if ticks < 0LL then
        0LL
    else if per_second <= 0LL then
        0LL
    else
        span_of(ticks, per_second)
