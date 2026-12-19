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

(* The two coordinates sit at fixed offsets of a span of at least 6 bytes: proven reads. *)
fn accepted{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    kind: OtAnchorKind,
    point: natLte(65535),
    dx: OtAdjustment,
    dy: OtAdjustment
):<1> OtAnchorRead =
    AnchorAccepted(@{
        kind = kind,
        x = ot_s16_at(b, s, 2),
        y = ot_s16_at(b, s, 4),
        point = point,
        dx = dx,
        dy = dy
    })

fn y_device{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 10 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    dx: OtAdjustment
):<1> OtAnchorRead =
    case+ ot_adjustment_parse_n(b, s, ot_u16_at(b, s, 8), 10) of
    | ~AdjustmentRejected(e) => AnchorRejected(e)
    | ~AdjustmentAccepted(dy) => accepted(b, s, AnchorDevices(), 0, dx, dy)

fn devices{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtAnchorRead =
    if s.length < 10 then
        AnchorRejected(ot_error(OtBounds(), s))
    else
        case+ ot_adjustment_parse_n(b, s, ot_u16_at(b, s, 6), 10) of
        | ~AdjustmentRejected(e) => AnchorRejected(e)
        | ~AdjustmentAccepted(dx) => y_device(b, s, dx)

fn format_of{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtAnchorRead = let
    val a = ot_adjustment_absent()
in
    case+ ot_u16_at(b, s, 0) of
    | 1 => accepted(b, s, AnchorCoordinates(), 0, a, a)
    | 2 =>
        if s.length < 8 then
            AnchorRejected(ot_error(OtBounds(), s))
        else
            accepted(b, s, AnchorContour(), ot_u16_at(b, s, 6), a, a)
    | 3 => devices(b, s)
    | _ => AnchorRejected(ot_error(OtFormat(), s))
end

implement ot_anchor_parse_n{n,o,l}(b, s) =
    if s.length < 6 then
        AnchorRejected(ot_error(OtBounds(), s))
    else
        format_of(b, s)

fn parse_bound{n:nat}(b: !BufN(n), s0: OtSpan):<1> OtAnchorRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        ot_anchor_parse_n(b, s)
    else
        AnchorRejected(ot_error(OtBounds(), s0))
end

implement ot_anchor_parse(b, s) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, s)
    val () = buf_unindex_borrow(b)
in
    r
end
