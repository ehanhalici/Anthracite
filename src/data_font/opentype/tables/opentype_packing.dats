#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_packing.sats"

implement ot_packing_of(code) =
    case+ code of
    | 1 => Some_vt(OtBits2())
    | 2 => Some_vt(OtBits4())
    | 3 => Some_vt(OtBits8())
    | _ => None_vt()

(* The width is 2, 4 or 8: each case multiplies by its constant, so no product of two
   variables is left to prove. *)
implement ot_packing_words(packing, v) =
    case+ packing of
    | OtBits2() => (v * 2 + 15) / 16
    | OtBits4() => (v * 4 + 15) / 16
    | OtBits8() => (v * 8 + 15) / 16

fn unused_of{r:nat | r < 16}(r: int(r)):<> [u:nat | u <= 15] int(u) = if r = 0 then 0 else 16 - r

implement ot_packing_unused(packing, v) =
    case+ packing of
    | OtBits2() => unused_of((v * 2) % 16)
    | OtBits4() => unused_of((v * 4) % 16)
    | OtBits8() => unused_of((v * 8) % 16)

implement ot_packing_slot(packing, i) =
    case+ packing of
    | OtBits2() => @{word = i / 8, after = 7 - i % 8}
    | OtBits4() => @{word = i / 4, after = 3 - i % 4}
    | OtBits8() => @{word = i / 2, after = 1 - i % 2}

(* 2^n by the three binary digits of n: the small cases are constants. *)
fn power_small{n:nat | n <= 4}(n: int(n)):<> [p:int | 1 <= p; p <= 16] int(p) =
    if n = 0 then
        1
    else if n = 1 then
        2
    else if n = 2 then
        4
    else if n = 3 then
        8
    else
        16

fn power_byte{n:nat | n <= 8}(n: int(n)):<> [p:int | 1 <= p; p <= 256] int(p) =
    if n >= 4 then
        16 * power_small(n - 4)
    else
        power_small(n)

implement ot_power2(n) =
    if n >= 8 then
        256 * power_byte(n - 8)
    else
        power_byte(n)

(* The word without its last a values: a divisions by the value base (a constant per width). *)
fun drop4{w:nat}{a:nat} .<a>. (word: int(w), a: int(a)):<> [v:nat | v <= w] int(v) =
    if a = 0 then word else drop4(word / 4, a - 1)

fun drop16{w:nat}{a:nat} .<a>. (word: int(w), a: int(a)):<> [v:nat | v <= w] int(v) =
    if a = 0 then word else drop16(word / 16, a - 1)

fun drop256{w:nat}{a:nat} .<a>. (word: int(w), a: int(a)):<> [v:nat | v <= w] int(v) =
    if a = 0 then word else drop256(word / 256, a - 1)

implement ot_packing_field(packing, word, after) =
    case+ packing of
    | OtBits2() => let
            val raw = drop4(word, after) % 4
        in
            if raw >= 2 then raw - 4 else raw
        end
    | OtBits4() => let
            val raw = drop16(word, after) % 16
        in
            if raw >= 8 then raw - 16 else raw
        end
    | OtBits8() => let
            val raw = drop256(word, after) % 256
        in
            if raw >= 128 then raw - 256 else raw
        end
