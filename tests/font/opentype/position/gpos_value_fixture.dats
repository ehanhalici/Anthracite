#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_value_contracts.sats"
#include "./../../../support/test_fill.hats"

fun scalar(b: !Buf, at: int, field: int, value: int): void =
    if ilt(field, 0) then
        ()
    else
        ot_fixture_put16(b, at + field, value)

fun device(b: !Buf, at: int, field: int, floor: int, index: int): void = let
    val d = (floor + (index * 8))
    val () = scalar(b, at, field, d)
    val () = ot_fixture_put16(b, d, if ieq(index, 3) then WORD16_MAX_VALUE else 5)
    val () = ot_fixture_put16(b, d + 2, if ieq(index, 3) then 65534 else 6)
    val () = ot_fixture_put16(
        b,
        d + 4,
        if ieq(index, 3) then
            WORD16_SIGN_BIT
        else
            (index + 1)
    )
    val word =
        case+ index of
        | 0 => 45056
        | 1 => 30720
        | 2 => 32640
        | _ => 0
in
    ot_fixture_put16(b, d + 6, word)
end

implement gpos_fixture_value(f) = let
    val b = buf_make(80)
    val () = test_fill(b)
    val floor = (8 + f.size)
    val () = scalar(b, 8, f.xp, WORD16_SIGN_BIT)
    and () = scalar(b, 8, f.yp, 32767)
    val () = scalar(b, 8, f.xa, WORD16_MAX_VALUE)
    and () = scalar(b, 8, f.ya, 1)
    val () = device(b, 8, f.xd, floor, 0)
    and () = device(b, 8, f.yd, floor, 1)
    val () = device(b, 8, f.xad, floor, 2)
    and () = device(b, 8, f.yad, floor, 3)
in
    b
end
