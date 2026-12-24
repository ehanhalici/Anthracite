#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/utf8_encoding.hats"

staload "mem.sats"
staload "flag.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/utf8/utf8.sats"
staload "os_win/wide.sats"

(* A character from FIRST_PAIRED on is a pair of surrogates, each with 10 bits of what is above it. *)
macdef FIRST_PAIRED = 0x10000
macdef HIGH_SURROGATE = 0xD800
macdef LOW_SURROGATE = 0xDC00
macdef LOW_SURROGATE_END = 0xE000
macdef PAIR_RADIX = 1024
macdef REPLACEMENT = 0xFFFD

typedef Unit = natLt(65536)

implement wide_free(w) = let
    val+ ~WideOf(units, _) = w
in
    bufn_free(units)
end

implement wide_units(w) = let
    val+ WideOf(_, u) = w
in
    u
end

implement wide_ptr(w) = let
    val+ WideOf(units, _) = w
in
    bufn_ptr(units)
end

(* ---- To Windows ----------------------------------------------------------------------- *)

fn unit_set{n,u:nat | 2 * u + 2 <= n; n <= SZ_MAX}(
    units: !BufN(n),
    u: int(u),
    v: Unit
):<!wrt> void = let
    val () = bufn_set(units, 2 * u, v % 256)
in
    bufn_set(units, 2 * u + 1, v / 256)
end

(* The character at unit u; behind it there is room for one unit more. *)
fn scalar_set{n,u:nat | 2 * u + 6 <= n; n <= SZ_MAX}(
    units: !BufN(n),
    u: int(u),
    c: UnicodeScalar
):<!wrt> [k:int | u < k; k <= u + 2] int(k) =
    if c < FIRST_PAIRED then let
        val () = unit_set(units, u, c)
    in
        u + 1
    end else let
        val above = c - FIRST_PAIRED
        val () = unit_set(units, u, HIGH_SURROGATE + above / PAIR_RADIX)
        val () = unit_set(units, u + 1, LOW_SURROGATE + above % PAIR_RADIX)
    in
        u + 2
    end

(* The most units a buffer has room for, with the unit of 0. *)
stadef UNITS_MAX = 536870909

macdef UNITS_MAX = 536870909

(* The bytes of text from o on, at unit u: how many units there are at its end, ~1 when a byte is no part
   of a character or the character is U+0000. A character of one, two or three bytes is one unit, and room
   for as many units as there are bytes, and two more, is always enough. *)
fun units_from{l,o,u,n:nat | u <= o; o <= l; 2 * l + 4 <= n; n <= SZ_MAX} .<l-o>. (
    text: !Buf,
    l: int(l),
    o: int(o),
    units: !BufN(n),
    u: int(u)
):<1> [r:int | ~1 <= r; r <= l] int(r) =
    if o >= l then
        u
    else let
        val step = utf8_advance(text, l, o)
        val c = step.value
    in
        if not(step.whole) then
            ~1
        else if c = 0 then
            ~1
        else let
            val next = scalar_set(units, u, c)
        in
            (* always: only a character of four bytes is two units *)
            if next <= step.next then units_from(text, l, step.next, units, next) else ~1
        end
    end

implement wide_of(text) = let
    val l = buf_len(text)
in
    if l > UNITS_MAX - 1 then
        WideRefused()
    else let
        val units = bufn_make(2 * l + 4)
        val u = units_from(text, l, 0, units, 0)
    in
        if u < 0 then let
            val () = bufn_free(units)
        in
            WideRefused()
        end else let
            val () = unit_set(units, u, 0)
        in
            WideReady(WideOf(units, u))
        end
    end
end

implement wide_of_cstr(text) = let
    var bytes: Buf = buf_make(cstr_len(text))
    val () = buf_push_cstr(bytes, text)
    val read = wide_of(bytes)
    val () = buf_free(bytes)
in
    read
end

(* ---- From Windows --------------------------------------------------------------------- *)

fn unit_get{m,i:nat | 2 * i + 2 <= m; m <= SZ_MAX}(units: !BufN(m), i: int(i)):<> Unit =
    bufn_get(units, 2 * i) + 256 * bufn_get(units, 2 * i + 1)

fn push_scalar(text: &Buf >> _, c: UnicodeScalar):<1> void =
    if c < 0x80 then
        buf_push(text, c)
    else if c < 0x800 then let
        val () = buf_push(text, UTF8_TWO_BYTE_BASE + c / 64)
    in
        buf_push(text, UTF8_CONTINUATION_BASE + c % 64)
    end else if c < 0x10000 then let
        val () = buf_push(text, UTF8_THREE_BYTE_BASE + c / 4096)
        val () = buf_push(text, UTF8_CONTINUATION_BASE + (c / 64) % 64)
    in
        buf_push(text, UTF8_CONTINUATION_BASE + c % 64)
    end else let
        val () = buf_push(text, UTF8_FOUR_BYTE_BASE + c / 262144)
        val () = buf_push(text, UTF8_CONTINUATION_BASE + (c / 4096) % 64)
        val () = buf_push(text, UTF8_CONTINUATION_BASE + (c / 64) % 64)
    in
        buf_push(text, UTF8_CONTINUATION_BASE + c % 64)
    end

(* The unit after i when it is the low half of a pair, else ~1. *)
fn low_after{m,u,i:nat | 2 * u <= m; m <= SZ_MAX; i < u}(
    units: !BufN(m),
    u: int(u),
    i: int(i)
):<> [v:int | v == ~1 || (0 <= v && v < 1024 && i + 2 <= u)] int(v) =
    if i + 1 < u then let
        val v = unit_get(units, i + 1)
    in
        if v < LOW_SURROGATE then
            ~1
        else if v < LOW_SURROGATE_END then
            v - LOW_SURROGATE
        else
            ~1
    end else
        ~1

fun scalars_from{m,u,i:nat | 2 * u <= m; m <= SZ_MAX; i <= u} .<u-i>. (
    units: !BufN(m),
    u: int(u),
    i: int(i),
    text: &Buf >> _,
    exact: Toggle
):<1> bool =
    if i >= u then
        is_on(exact)
    else let
        val v = unit_get(units, i)
    in
        if v < HIGH_SURROGATE then let
            val () = push_scalar(text, v)
        in
            scalars_from(units, u, i + 1, text, exact)
        end else if v >= LOW_SURROGATE_END then let
            val () = push_scalar(text, v)
        in
            scalars_from(units, u, i + 1, text, exact)
        end else let
            val low = (
                if v < LOW_SURROGATE then
                    low_after(units, u, i)
                else
                    ~1
            ): [w:int | w == ~1 || (0 <= w && w < 1024 && i + 2 <= u)] int(w)
        in
            if low < 0 then let
                val () = push_scalar(text, REPLACEMENT)
            in
                scalars_from(units, u, i + 1, text, Off())
            end else let
                val high = (
                    if v < LOW_SURROGATE then
                        v - HIGH_SURROGATE
                    else
                        0
                ): natLt(1024)
                val () = push_scalar(text, FIRST_PAIRED + high * PAIR_RADIX + low)
            in
                scalars_from(units, u, i + 2, text, exact)
            end
        end
    end

implement text_of_wide(units, u, text) = scalars_from(units, u, 0, text, On())
