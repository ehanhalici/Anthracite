#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_anchor.sats"

fn field{nb:nat}(
    b: !BufN(nb),
    units: GlyphUnits,
    ppem: GlyphPpem,
    design: GlyphDesign,
    mark: OtAdjustment,
    target: OtAdjustment
):<1> GlyphCoordinate = let
    val a = ot_adjustment_sample_n(b, mark, ppem)
    and c = ot_adjustment_sample_n(b, target, ppem)
in
    case+ a.kind of
    | PixelVariation() => @{status = PositionVariation(), value = 0}
    | PixelOutside() => @{status = PositionDevice(), value = 0}
    | PixelResolved() =>
        case+ c.kind of
        | PixelVariation() => @{status = PositionVariation(), value = 0}
        | PixelOutside() => @{status = PositionDevice(), value = 0}
        | PixelResolved() => glyph_position_coordinate(units, ppem, design, c.pixels - a.pixels)
end

implement glyph_position_anchor_delta(b, s, a, c) = let
    val x = field(b, s.units, s.xPpem, c.x - a.x, a.dx, c.dx)
    val y = field(b, s.units, s.yPpem, c.y - a.y, a.dy, c.dy)
in
    @{
        status =
            if glyph_position_ready(x.status) then
                y.status
            else
                x.status,
        x = x.value,
        y = y.value
    }
end

implement glyph_position_anchor_sample(b, s, a) = let
    val none = ot_adjustment_absent()
    val zero: OtAnchorInfo = @{
        kind = AnchorCoordinates(),
        x = 0,
        y = 0,
        point = 0,
        dx = none,
        dy = none
    }
in
    glyph_position_anchor_delta(b, s, zero, a)
end
