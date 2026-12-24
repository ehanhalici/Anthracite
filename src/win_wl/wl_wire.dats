#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "win_wl/wl_wire.sats"
#include "foundation/quotient.hats"

(* ---- Words ---- *)

(* The 16 high bits of a word without its top bit. *)
fn upper_half{w:nat | w <= I32_MAX}(w: int(w)):<> [h:nat | h < 32768] int(h) = let
    prval () = quotient_le{w,65536}()
    prval () = quotient_lt{w}{65536}{32768,2147483648}(mul_make{32768,65536}())
in
    w / 65536
end

(* The word without its top bit, when that is set. *)
fn without_top{w:int | I32_MIN <= w; w < 0}(w: int(w)):<> [r:nat | r <= I32_MAX] int(r) =
    (w + 2147483647) + 1

implement word_of(v) = @{bits = v}

implement word_same(a, b) = a.bits = b.bits

implement word_is(w, v) = w.bits = v

implement word_count(w) = let
    val b = w.bits
in
    if b >= 0 then b else 2147483647
end

implement word_held(w, lo, hi) = let
    val b = w.bits
in
    if b < lo then lo else if b > hi then hi else b
end

implement word_high(w) = let
    val b = w.bits
in
    if b >= 0 then
        upper_half(b)
    else
        upper_half(without_top(b)) + 32768
end

implement word_low(w) = let
    val b = w.bits
in
    if b >= 0 then
        b % 65536
    else
        without_top(b) % 65536
end

implement word_has(w, mask) = quotient(word_low(w), mask) % 2 = 1

implement word_at(b, i) = @{bits = bufn_get32(b, i)}

implement message_head(input, s, e) =
    if 4 * s + 8 <= e then let
        val size = word_high(word_at(input, s + 1))
        val z = quotient(size, 4)
    in
        if z < 2 then
            HEAD_BROKEN
        else if 4 * z <> size then
            HEAD_BROKEN
        else if 4 * s + size <= e then
            z
        else
            HEAD_PARTIAL
    end else
        HEAD_PARTIAL

(* ---- Texts ---- *)

implement text_bytes(input, i, e) = let
    val n = bufn_get32(input, i)
in
    if n < 0 then
        ~1
    else if n <= 4 * (e - i - 1) then
        n
    else
        ~1
end

(* The words of n bytes. *)
fn words_of{n:nat | n <= INPUT_BYTES}(n: int(n)):<> [q:nat | n <= 4 * q; 4 * q < n + 4] int(q) = let
    prval [q:int,r:int] pdm = divmod_istot{n + 3,4}()
    prval () = divmod_mul_elim(pdm)
    prval () = mul_elim(divmod_elim(pdm))
in
    (n + 3) / 4
end

implement text_end(i, e, n) = i + 1 + words_of(n)

fn char_byte(c: char):<> ByteValue = byte_nat(byte_of_uint(char2u2uint0(c)))

fun same_from{b,n,k,m:nat | b + n <= INPUT_BYTES; k < n; k <= m} .<n-k>. (
    input: !InputBytes,
    b: int(b),
    n: int(n),
    k: int(k),
    s: string(m)
):<> bool = let
    val byte = bufn_get(input, b + k)
in
    if string_is_atend(s, k) then
        byte = 0 andalso k + 1 = n
    else if byte = char_byte(string_get_at_gint(s, k)) then (
        if k + 1 < n then
            same_from(input, b, n, k + 1, s)
        else
            false
    ) else
        false
end

implement text_is(input, b, n, s) =
    if n > 0 then
        same_from(input, b, n, 0, airlock_string(s))
    else
        false

(* ---- What goes out ---- *)

implement put_word(out, m, w) = bufn_set32(out, m, w.bits)

implement put_head(out, m, object, number, words) = let
    val () = bufn_set32(out, m, object.bits)
in
    bufn_set32(out, m + 1, 65536 * (4 * words) + number)
end

(* The bytes of s from its kth on, then NULs, to the bytes b .. e - 1. *)
fun put_bytes{b,e,k,n:nat | b <= e; e <= OUTPUT_BYTES; k <= n; n <= TEXT_CHARS} .<e-b>. (
    out: !OutputBytes,
    b: int(b),
    e: int(e),
    s: string(n),
    k: int(k)
):<!wrt> void =
    if b >= e then
        ()
    else if string_is_atend(s, k) then let
        val () = bufn_set(out, b, 0)
    in
        put_bytes(out, b + 1, e, s, k)
    end else let
        val () = bufn_set(out, b, char_byte(string_get_at_gint(s, k)))
    in
        put_bytes(out, b + 1, e, s, k + 1)
    end

implement put_text(out, m, s) = let
    val bytes = sz2i(string1_length(s)) + 1
    val r = m + 1 + words_of(bytes)
    val () = bufn_set32(out, m, bytes)
    val () = put_bytes(out, 4 * m + 4, 4 * r, s, 0)
in
    r
end
