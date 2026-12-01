#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"

fn continuation{v:int}(b: int(v)):<> bool(0x80 <= v && v <= 0xBF) =
    (b >= UTF8_CONTINUATION_BASE) * (b <= UTF8_CONTINUATION_LIMIT)

(* The value bound before the last `left` continuation bytes: each one multiplies the value by
   64 and adds at most 63, so a value below the bound for `left` stays below 2^21 at the end. *)
stadef TAIL_FITS(left:int,v:int) =
    (left == 0 && v < UTF8_VALUE_LIMIT)
        || (left == 1 && v < 32768)
        || (left == 2 && v < 512)
        || (left == 3 && v < 8)

(* A lead byte: the continuation bytes it announces (1..3) and the value of its payload bits,
   or 0 continuation bytes for a byte that leads no sequence (0x80..0xC1, 0xF5.., ~1; ASCII is
   decoded before). *)
typedef Utf8Lead = [t,x:nat | t <= 3; TAIL_FITS(t,x)] @(int(t), int(x))

fn lead_of{v:int | ~1 <= v; v < 256}(lead: int(v)):<> Utf8Lead =
    if lead < UTF8_TWO_BYTE_MIN_LEAD then
        @(0, 0)
    else if lead <= UTF8_TWO_BYTE_MAX_LEAD then
        @(1, lead - UTF8_TWO_BYTE_BASE)
    else if lead <= UTF8_THREE_BYTE_MAX_LEAD then
        @(2, lead - UTF8_THREE_BYTE_BASE)
    else if lead <= UTF8_FOUR_BYTE_MAX_LEAD then
        @(3, lead - UTF8_FOUR_BYTE_BASE)
    else
        @(0, 0)

fn second_valid{v:int}(lead: int, b: int(v)):<> bool =
    if lead = UTF8_THREE_BYTE_BASE then
        b >= UTF8_THREE_BYTE_MIN_SECOND andalso b <= UTF8_CONTINUATION_LIMIT
    else if lead = UTF8_SURROGATE_LEAD then
        b >= UTF8_CONTINUATION_BASE andalso b <= UTF8_SURROGATE_MAX_SECOND
    else if lead = UTF8_FOUR_BYTE_BASE then
        b >= UTF8_FOUR_BYTE_MIN_SECOND andalso b <= UTF8_CONTINUATION_LIMIT
    else if lead = UTF8_FOUR_BYTE_MAX_LEAD then
        b >= UTF8_CONTINUATION_BASE andalso b <= UTF8_FOUR_BYTE_MAX_SECOND
    else
        continuation(b)

(* A decoded window prefix: k bytes consumed (lo <= k <= hi). *)
typedef Utf8Taken(lo:int,hi:int) = [k:int | lo <= k; k <= hi] @{
    whole = bool,
    value = Utf8Value,
    taken = int(k)
}

fn malformed{k,hi:int | k <= hi}(taken: int(k)):<> Utf8Taken(k, hi) =
    @{whole = false, value = 0, taken = taken}

fn scalar{k,hi:int | k <= hi}(value: Utf8Value, taken: int(k)):<> Utf8Taken(k, hi) =
    @{whole = true, value = value, taken = taken}

fn byte_at{a,i:nat | i < 4}(w: Utf8WindowOf(a), index: int(i)):<> Utf8Byte =
    if index = 0 then
        w.first
    else if index = 1 then
        w.second
    else if index = 2 then
        w.third
    else
        w.fourth

(* The consumed length idx only grows, one per continuation byte, and stays within the window. *)
fun decode_tail
    {a:int | a <= 4}
    {left:nat}
    {idx:nat | idx <= a; idx + left <= 4}
    {v:nat | TAIL_FITS(left,v)}
    .<left>.
(left: int(left), w: Utf8WindowOf(a), idx: int(idx), value: int(v)):<> Utf8Taken(idx, a) =
    if left = 0 then
        scalar{idx,a}(value, idx)
    else if idx >= w.available then
        malformed{idx,a}(idx)
    else let
        val byte = byte_at(w, idx)
    in
        if continuation(byte) then
            decode_tail(
                left - 1,
                w,
                idx + 1,
                value * UTF8_CONTINUATION_RADIX + (byte - UTF8_CONTINUATION_BASE)
            )
        else
            malformed{idx,a}(idx)
    end

fn decode_multibyte{a:int | 1 <= a; a <= 4}{v:int | ~1 <= v; v < 256}(
    w: Utf8WindowOf(a),
    lead: int(v)
):<> Utf8Taken(1, a) = let
    val @(left, initial) = lead_of(lead)
in
    if left = 0 then
        malformed{1,a}(1)
    else if w.available <= 1 then
        malformed{1,a}(1)
    else if not(second_valid(lead, w.second)) then
        malformed{1,a}(1)
    else
        decode_tail(left, w, 1, initial)
end

fn decode{a:int | 1 <= a; a <= 4}(w: Utf8WindowOf(a)):<> Utf8Taken(1, a) = let
    val lead = w.first
in
    if lead < 0 then
        decode_multibyte(w, lead)
    else if lead < ASCII_LIMIT then
        scalar{1,a}(lead, 1)
    else
        decode_multibyte(w, lead)
end

implement utf8_window_size(limit, offset) = let
    val left = limit - offset
in
    if left >= 4 then 4 else left
end

(* The offset after k of the window's bytes, o + k, is l - ((l - o) - k): each difference is of
   naturals, so it fits an int with no upper bound on the limit. *)
implement utf8_window_advance{a}{l,o}(w, limit, offset) = let
    val step = decode(w)
in
    @{whole = step.whole, value = step.value, next = limit - ((limit - offset) - step.taken)}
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
