#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_packing.sats"

implement ot_packing_of(code) =
    case+ code of
    | 1 => Some_vt(OtBits2())
    | 2 => Some_vt(OtBits4())
    | 3 => Some_vt(OtBits8())
    | _ => None_vt()

implement ot_packing_bits(p) =
    case+ p of
    | OtBits2() => 2
    | OtBits4() => 4
    | OtBits8() => 8

implement ot_packing_base(p) =
    case+ p of
    | OtBits2() => 4
    | OtBits4() => 16
    | OtBits8() => 256

fun power{n:nat} .<n>. (n: int(n), value: int): int =
    if n = 0 then
        value
    else
        power(n - 1, imul(value, 2))

implement ot_power2(n) = power(n, 1)

fun mod_nat16{a:nat}(a: int(a)): [r:nat | r < 16] int(r) = let
    val (_ | r) = g1int_nmod2(a, 16)
in
    r
end

implement ot_mod16(a) = let
    val a1 = airlock_int(a)
in
    if a1 >= 0 then
        mod_nat16(a1)
    else let
        val r = mod_nat16(~a1)
    in
        if r = 0 then 0 else 16 - r
    end
end
