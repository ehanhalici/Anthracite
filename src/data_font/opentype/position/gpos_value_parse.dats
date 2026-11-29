#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_work.sats"

fun device{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int,
    field: int,
    floor: int
): OtAdjustmentRead = let
    val w = ot_value_device_offset_n(b, s, at, field)
in
    if w.ok then
        ot_adjustment_parse_n(b, s, w.value, floor)
    else
        AdjustmentRejected(ot_error(OtBounds(), s))
end

fun y_advance{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int,
    f: OtValueFormat,
    floor: int,
    xp: OtAdjustment,
    yp: OtAdjustment,
    xa: OtAdjustment
): OtValueRead =
    case+ device(b, s, at, f.yad, floor) of
    | ~AdjustmentRejected(e) => ValueRejected(e)
    | ~AdjustmentAccepted(ya) => ValueAccepted(@{
            units = ot_value_units_n(b, s, at, f),
            xPlace = xp,
            yPlace = yp,
            xAdvance = xa,
            yAdvance = ya
        })

fun x_advance{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int,
    f: OtValueFormat,
    floor: int,
    xp: OtAdjustment,
    yp: OtAdjustment
): OtValueRead =
    case+ device(b, s, at, f.xad, floor) of
    | ~AdjustmentRejected(e) => ValueRejected(e)
    | ~AdjustmentAccepted(xa) => y_advance(b, s, at, f, floor, xp, yp, xa)

fun y_place{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int,
    f: OtValueFormat,
    floor: int,
    xp: OtAdjustment
): OtValueRead =
    case+ device(b, s, at, f.yd, floor) of
    | ~AdjustmentRejected(e) => ValueRejected(e)
    | ~AdjustmentAccepted(yp) => x_advance(b, s, at, f, floor, xp, yp)

implement ot_value_parse_n(b, s, at, f, floor) =
    if ilt(at, 0)
        orelse igt(at, s.length)
        orelse ilt(f.size, 0)
        orelse igt(f.size, isub(s.length, at))
        orelse ilt(floor, iadd(at, f.size))
        orelse igt(floor, s.length)
    then
        ValueRejected(ot_error(OtBounds(), s))
    else
        case+ device(b, s, at, f.xd, floor) of
        | ~AdjustmentRejected(e) => ValueRejected(e)
        | ~AdjustmentAccepted(xp) => y_place(b, s, at, f, floor, xp)

fun parse_bound{n:nat}(
    b: !BufN(n),
    s0: OtSpan,
    at: int,
    f: OtValueFormat,
    floor: int
): OtValueRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        ot_value_parse_n(b, s, at, f, floor)
    else
        ValueRejected(ot_error(OtBounds(), s0))
end

implement ot_value_parse(b, s, at, f, floor) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, s, at, f, floor)
    val () = buf_unindex_borrow(b)
in
    r
end
