#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"

fun continuation(b: int): bool =
    ige(b, UTF8_CONTINUATION_BASE) andalso ile(b, UTF8_CONTINUATION_LIMIT)

fun sequence_length(b: int): int =
    if ige(b, UTF8_TWO_BYTE_MIN_LEAD) andalso ile(b, UTF8_TWO_BYTE_MAX_LEAD) then
        2
    else if ige(b, UTF8_THREE_BYTE_BASE) andalso ile(b, UTF8_THREE_BYTE_MAX_LEAD) then
        3
    else if ige(b, UTF8_FOUR_BYTE_BASE) andalso ile(b, UTF8_FOUR_BYTE_MAX_LEAD) then
        UTF8_MAX_SEQUENCE_BYTES
    else
        0

fun second_valid(lead: int, b: int): bool =
    if ieq(lead, UTF8_THREE_BYTE_BASE) then
        ige(b, UTF8_THREE_BYTE_MIN_SECOND) andalso ile(b, UTF8_CONTINUATION_LIMIT)
    else if ieq(lead, UTF8_SURROGATE_LEAD) then
        ige(b, UTF8_CONTINUATION_BASE) andalso ile(b, UTF8_SURROGATE_MAX_SECOND)
    else if ieq(lead, UTF8_FOUR_BYTE_BASE) then
        ige(b, UTF8_FOUR_BYTE_MIN_SECOND) andalso ile(b, UTF8_CONTINUATION_LIMIT)
    else if ieq(lead, UTF8_FOUR_BYTE_MAX_LEAD) then
        ige(b, UTF8_CONTINUATION_BASE) andalso ile(b, UTF8_FOUR_BYTE_MAX_SECOND)
    else
        continuation(b)

fun initial_value(lead: int, count: int): int =
    if ieq(count, 2) then
        isub(lead, UTF8_TWO_BYTE_BASE)
    else if ieq(count, 3) then
        isub(lead, UTF8_THREE_BYTE_BASE)
    else
        isub(lead, UTF8_FOUR_BYTE_BASE)

typedef Utf8From(lo:int,hi:int) = [k:int | lo <= k; k <= hi] @{
    whole = bool,
    value = int,
    next = int(k)
}

fun malformed{p,hi:int | p <= hi}(offset: int(p)): Utf8From(p, hi) =
    @{whole = false, value = 0, next = offset}

fun scalar{p,hi:int | p <= hi}(value: int, offset: int(p)): Utf8From(p, hi) =
    @{whole = true, value = value, next = offset}

fun byte_at{a:int}(w: Utf8WindowOf(a), index: int): int =
    if ieq(index, 0) then
        w.first
    else if ieq(index, 1) then
        w.second
    else if ieq(index, 2) then
        w.third
    else
        w.fourth

(* The consumed length idx only grows, one per continuation byte, and stays within the window. *)
fun decode_tail{a:int}{o:nat}{left:nat}{idx:nat | idx <= a} .<left>. (
    left: int(left),
    w: Utf8WindowOf(a),
    idx: int(idx),
    base: int(o),
    value: int
): Utf8From(o + idx, o + a) =
    if left = 0 then
        scalar{o + idx,o + a}(value, base + idx)
    else if idx >= w.available then
        malformed{o + idx,o + a}(base + idx)
    else let
        val byte = byte_at(w, idx)
    in
        if not(continuation(byte)) then
            malformed{o + idx,o + a}(base + idx)
        else
            decode_tail(
                left - 1,
                w,
                idx + 1,
                base,
                iadd(imul(value, UTF8_CONTINUATION_RADIX), isub(byte, UTF8_CONTINUATION_BASE))
            )
    end

fun decode_multibyte{a:int | 1 <= a}{o:nat}(
    w: Utf8WindowOf(a),
    offset: int(o),
    lead: int
): Utf8Advance(o, o + a) = let
    val count = sequence_length(lead)
in
    if ieq(count, 0) orelse ile(w.available, 1) then
        malformed{o + 1,o + a}(offset + 1)
    else if not(second_valid(lead, w.second)) then
        malformed{o + 1,o + a}(offset + 1)
    else let
        val [k:int] left = airlock_int(isub(count, 1))
    in
        if left >= 0 then
            decode_tail(left, w, 1, offset, initial_value(lead, count))
        else
            malformed{o + 1,o + a}(offset + 1)
    end
end

implement utf8_window_advance{a}{o}(w, offset) = let
    val lead = w.first
in
    if ige(lead, 0) andalso ilt(lead, ASCII_LIMIT) then
        scalar{o + 1,o + a}(lead, offset + 1)
    else
        decode_multibyte(w, offset, lead)
end

implement utf8_step_of{o}{m}(step, offset) =
    @{
        kind =
            if step.whole then
                Utf8Scalar()
            else
                Utf8Malformed(),
        value = step.value,
        next = step.next
    }

fun ended(offset: int): Utf8Step = @{kind = Utf8End(), value = 0, next = offset}

fun stepped{a:int | 1 <= a; a <= 4}(w: Utf8Window, a: int(a), offset: int): Utf8Step = let
    val [i:int] o = airlock_int(offset)
in
    if o < 0 then
        ended(offset)
    else let
        val window: Utf8WindowOf(a) = @{
            available = a,
            first = w.first,
            second = w.second,
            third = w.third,
            fourth = w.fourth
        }
        val step = utf8_window_advance(window, o)
    in
        utf8_step_of{i}{i + a}(step, o)
    end
end

implement utf8_window_step(w, offset) = let
    val a = airlock_int(w.available)
in
    if igt(offset, isub(SIGNED_INT_MAX_VALUE, w.available)) then
        ended(offset)
    else if a < 1 then
        ended(offset)
    else if a > 4 then
        ended(offset)
    else
        stepped(w, a, offset)
end
