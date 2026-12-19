#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_work.sats"

fn device{n,o,l,a,z,fl:nat | o + l <= n; o + l <= SZ_MAX; a + z <= l; fl <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int(a),
    field: OtFieldOffsetIn(z),
    floor: int(fl)
):<1> OtAdjustmentRead =
    ot_adjustment_parse_n(b, s, ot_value_device_at{n,o,l,a,z}(b, s, at, field), floor)

fn y_advance{n,o,l,a,z,fl:nat | o + l <= n; o + l <= SZ_MAX; a + z <= l; fl <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int(a),
    f: OtValueFormatOf(z),
    floor: int(fl),
    xp: OtAdjustment,
    yp: OtAdjustment,
    xa: OtAdjustment
):<1> OtValueRead =
    case+ device{n,o,l,a,z,fl}(b, s, at, f.yad, floor) of
    | ~AdjustmentRejected(e) => ValueRejected(e)
    | ~AdjustmentAccepted(ya) => ValueAccepted(@{
            units = ot_value_units_at(b, s, at, f),
            xPlace = xp,
            yPlace = yp,
            xAdvance = xa,
            yAdvance = ya
        })

fn x_advance{n,o,l,a,z,fl:nat | o + l <= n; o + l <= SZ_MAX; a + z <= l; fl <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int(a),
    f: OtValueFormatOf(z),
    floor: int(fl),
    xp: OtAdjustment,
    yp: OtAdjustment
):<1> OtValueRead =
    case+ device{n,o,l,a,z,fl}(b, s, at, f.xad, floor) of
    | ~AdjustmentRejected(e) => ValueRejected(e)
    | ~AdjustmentAccepted(xa) => y_advance(b, s, at, f, floor, xp, yp, xa)

fn y_place{n,o,l,a,z,fl:nat | o + l <= n; o + l <= SZ_MAX; a + z <= l; fl <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int(a),
    f: OtValueFormatOf(z),
    floor: int(fl),
    xp: OtAdjustment
):<1> OtValueRead =
    case+ device{n,o,l,a,z,fl}(b, s, at, f.yd, floor) of
    | ~AdjustmentRejected(e) => ValueRejected(e)
    | ~AdjustmentAccepted(yp) => x_advance(b, s, at, f, floor, xp, yp)

implement ot_value_parse_at{n,o,l,a,z,fl}(b, s, at, f, floor) =
    case+ device{n,o,l,a,z,fl}(b, s, at, f.xd, floor) of
    | ~AdjustmentRejected(e) => ValueRejected(e)
    | ~AdjustmentAccepted(xp) => y_place(b, s, at, f, floor, xp)

(* The record of the format at the offset, and the floor after its end, inside the parent: the
   plain face's numbers are tested here against the parent (the offset and the floor lie in it, the
   record ends at or before the floor), and the parse that follows has no bounds test. *)
fn parse_in{n,o,l,a,z,fl:nat | o + l <= n; o + l <= SZ_MAX; a <= l; fl <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int(a),
    f: OtValueFormatOf(z),
    floor: int(fl)
):<1> OtValueRead =
    if f.size <= floor - at then
        ot_value_parse_at(b, s, at, f, floor)
    else
        ValueRejected(ot_error(OtBounds(), s))

(* The caller's offset and floor are any ints (the test-only face's one gate: the lift is
   airlock_int, the comparisons are the face's own). *)
fn parse_gated{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at0: int,
    f: OtValueFormat,
    floor0: int
):<1> OtValueRead = let
    val image = bufn_capacity(b) (* its type states n <= SZ_MAX *)
    val at = airlock_int(at0)
    and floor = airlock_int(floor0)
in
    if at < 0 then
        ValueRejected(ot_error(OtBounds(), s))
    else if at > s.length then
        ValueRejected(ot_error(OtBounds(), s))
    else if floor < 0 then
        ValueRejected(ot_error(OtBounds(), s))
    else if floor > s.length then
        ValueRejected(ot_error(OtBounds(), s))
    else
        parse_in(b, s, at, f, floor)
end

fn parse_bound{n:nat}(
    b: !BufN(n),
    s0: OtSpan,
    at: int,
    f: OtValueFormat,
    floor: int
):<1> OtValueRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_gated(b, s, at, f, floor)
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
