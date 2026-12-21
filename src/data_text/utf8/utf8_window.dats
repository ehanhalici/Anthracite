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

(* The code space bound: static facts below name it (data_text/unicode/unicode_scalar.sats). *)
staload "data_text/unicode/unicode_scalar.sats"

fn continuation{v:int}(b: int(v)):<> bool(0x80 <= v && v <= 0xBF) =
    (b >= UTF8_CONTINUATION_BASE) * (b <= UTF8_CONTINUATION_LIMIT)

(* The value bound before the last `left` continuation bytes: each one multiplies the value by
   64 and adds at most 63, so a value below the bound for `left` is a scalar at the end (272 and
   17408 are 0x110000 / 4096 and 0x110000 / 64). *)
stadef TAIL_FITS(left:int,v:int) =
    (left == 0 && v < UNICODE_SCALARS) || (left == 1 && v < 17408) || (left == 2 && v < 272)

(* A lead byte v: the continuation bytes it announces (1..3) and the value of its payload bits,
   or 0 continuation bytes for a byte that leads no sequence (0x80..0xC1, 0xF5.., ~1; ASCII is
   decoded before). *)
stadef LEAD_FITS(v:int,t:int,x:int) =
    (t == 0 && x == 0)
        || (t == 1 && x < 32)
        || (t == 2 && x < 16)
        || (t == 3 && x <= 4 && x == v - 0xF0)
typedef Utf8Lead(v:int) = [t,x:nat | LEAD_FITS(v,t,x)] @(int(t), int(x))

fn lead_of{v:int | ~1 <= v; v < 256}(lead: int(v)):<> Utf8Lead(v) =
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

(* Whether b may follow the lead: a continuation byte, and after 0xF4 one that keeps the value
   inside the code space. *)
stadef SECOND_FITS(l:int,b:int) = 0x80 <= b && b <= 0xBF && (l != 0xF4 || b <= 0x8F)

fn second_valid{l,v:int}(lead: int(l), b: int(v)):<> [ok:bool | ~ok || SECOND_FITS(l,v)] bool(ok) =
    if lead = UTF8_THREE_BYTE_BASE then
        (b >= UTF8_THREE_BYTE_MIN_SECOND) * (b <= UTF8_CONTINUATION_LIMIT)
    else if lead = UTF8_SURROGATE_LEAD then
        (b >= UTF8_CONTINUATION_BASE) * (b <= UTF8_SURROGATE_MAX_SECOND)
    else if lead = UTF8_FOUR_BYTE_BASE then
        (b >= UTF8_FOUR_BYTE_MIN_SECOND) * (b <= UTF8_CONTINUATION_LIMIT)
    else if lead = UTF8_FOUR_BYTE_MAX_LEAD then
        (b >= UTF8_CONTINUATION_BASE) * (b <= UTF8_FOUR_BYTE_MAX_SECOND)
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
    val second = w.second
in
    if left = 0 then
        malformed{1,a}(1)
    else if w.available <= 1 then
        malformed{1,a}(1)
    else if second_valid(lead, second) then
        decode_tail(
            left - 1,
            w,
            2,
            initial * UTF8_CONTINUATION_RADIX + (second - UTF8_CONTINUATION_BASE)
        )
    else
        malformed{1,a}(1)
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

(* The byte k places before the offset (k = 1 is the byte just before it). *)
fn tail_byte{a:int}{k:int | 1 <= k; k <= 4}(tail: Utf8TailOf(a), k: int(k)):<> Utf8Byte =
    if k = 1 then
        tail.one
    else if k = 2 then
        tail.two
    else if k = 3 then
        tail.three
    else
        tail.four

(* Byte j of the k bytes that end at the offset, or 0 past them (never decoded). *)
fn window_byte{a:int}{k:int | 1 <= k; k <= 4}{j:nat | j < 4}(
    tail: Utf8TailOf(a),
    k: int(k),
    j: int(j)
):<> Utf8Byte = if j < k then tail_byte(tail, k - j) else 0

(* The candidate start k bytes back: it is the start when its forward step, in the text that ends
   at the offset, ends exactly there; otherwise the trailing byte stands alone. *)
fn candidate{a:int | 1 <= a; a <= 4}{o:int | a <= o}{k:int | 1 <= k; k <= a}(
    tail: Utf8TailOf(a),
    offset: int(o),
    k: int(k)
):<> [r:nat | r < o] int(r) = let
    val start = offset - k
    val window: Utf8WindowOf(k) = @{
        available = k,
        first = window_byte(tail, k, 0),
        second = window_byte(tail, k, 1),
        third = window_byte(tail, k, 2),
        fourth = window_byte(tail, k, 3)
    }
    val step = utf8_window_advance(window, offset, start)
in
    if step.next = offset then start else offset - 1
end

(* The first byte that is not a continuation byte, looking back: k grows toward the bytes
   available, which is the metric. Only continuation bytes lie between it and the offset. *)
fun scan{a:int | 1 <= a; a <= 4}{o:int | a <= o}{k:int | 1 <= k; k <= a} .<a-k>. (
    tail: Utf8TailOf(a),
    offset: int(o),
    k: int(k)
):<> [r:nat | r < o] int(r) =
    if not(continuation(tail_byte(tail, k))) then
        candidate(tail, offset, k)
    else if k >= tail.available then
        offset - 1
    else
        scan(tail, offset, k + 1)

implement utf8_tail_size(offset) = if offset >= 4 then 4 else offset

implement utf8_retreat(tail, offset) = scan(tail, offset, 1)

(* The byte k places before the offset, or 0 past the readable count (never decoded). *)
fn back_byte{a,o,k:nat | a <= o}(
    source: !Buf,
    offset: int(o),
    size: int(a),
    k: int(k)
):<1> Utf8Byte =
    if k <= size then
        buf_peek(source, offset - k)
    else
        0

implement utf8_back{o}(source, offset) =
    if offset = 0 then
        0
    else let
        val [a:int] size = utf8_tail_size(offset)
        val tail: Utf8TailOf(a) = @{
            available = size,
            one = back_byte(source, offset, size, 1),
            two = back_byte(source, offset, size, 2),
            three = back_byte(source, offset, size, 3),
            four = back_byte(source, offset, size, 4)
        }
    in
        utf8_retreat(tail, offset)
    end
