#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"

staload "effect/need.sats"
staload "os_win/files_time.sats"
staload "os_win/base/numbers.sats"
staload _ = "foundation/doc_pixel.dats"

implement word_of(word) = word_number(word)

implement ticks_of_words(high, low) =
    if high <= 2147483647LL then
        high * 4294967296LL + low
    else
        0LL

(* The low 32 bits of a value as the word of a call: the C conversion of a long long to an unsigned int. *)
fn word_from(v: Word):<> uint =
    if v <= 2147483647LL then
        g0int2uint_int_uint(int_of_llint(v))
    else
        g0int2uint_int_uint(int_of_llint(v - 4294967296LL))

fn high_of{t:nat | t <= I64_MAX}(ticks: llint(t)):<> uint = let
    prval () = quotient_le{t,4294967296}()
    prval () = quotient_mul_le{t}{4294967296}()
in
    word_from(ticks / 4294967296LL)
end

implement high_word(ticks) = high_of(ticks)

implement low_word(ticks) = word_from(ticks % 4294967296LL)

(* Between the start of 1601 and that of 1970. *)
macdef EPOCH_SECONDS = 11644473600LL
macdef TICKS_IN_SECOND = 10000000LL

fn seconds_of{t:nat | t <= I64_MAX}(ticks: llint(t)):<> TickSeconds = let
    prval () = quotient_le{t,10000000}()
    prval () = quotient_mul_le{t}{10000000}()
in
    ticks / TICKS_IN_SECOND - EPOCH_SECONDS
end

implement tick_seconds(ticks) = seconds_of(ticks)

implement tick_part(ticks) = int_of_llint(ticks % TICKS_IN_SECOND) * 100

(* The seconds since 1601 from which on a time is refused: its ticks and a part of a second would not fit. *)
stadef SECONDS_END = 922337203685

macdef SECONDS_END = 922337203685LL

(* No time Windows counts. *)
macdef NO_TICKS = 0LL - 1LL

(* The seconds between the start of 1601 and those given, below 0 for a time that is before it or past the last. The sum is one
   of 64 bits without a sign, in which a number below 0 is 2^64 more: it is exact for what passed the two questions. *)
fn since_1601(seconds: llint):<> [s:int | ~1 <= s; s < SECONDS_END] llint(s) =
    if g0int_lt_llint(seconds, 0LL - EPOCH_SECONDS) then
        NO_TICKS
    else if g0int_gt_llint(seconds, SECONDS_END - EPOCH_SECONDS) then
        NO_TICKS
    else let
        val since =
            whole_number(g0uint_add_ullint(g0int2uint_llint_ullint(seconds), 11644473600ULL))
    in
        if since < SECONDS_END then since else NO_TICKS
    end

implement ticks_at(seconds, nanoseconds) = let
    val since = since_1601(seconds)
in
    if since < 0LL then
        NO_TICKS
    else let
        val ticks = since * TICKS_IN_SECOND + llint_of_int(nanoseconds / 100)
    in
        if ticks > 0LL then ticks else NO_TICKS
    end
end
