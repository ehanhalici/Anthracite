#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "os/cstr.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/saturating.hats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/private/font_run_work.sats"

(* Same bound as font_finite (font_math); kept local so this module links on its own. *)
fn quad_finite(d: double):<> double =
    if d >= 0.0 then
        (if d >= 536870911.0 then 536870911.0 else d)
    else if d < 0.0 then
        (if d <= ~536870911.0 then ~536870911.0 else d)
    else
        0.0

fn quad_ratio(num: natLte(65535), den: natLte(65535)):<1> double =
    if den <= 0 then
        0.0
    else
        quad_finite(n_i2d(num) / n_i2d(den))

implement font_run_initial(d, e) =
    case+ d of
    | PositionLTR() => @{x = 0, y = 0}
    | PositionRTL() => @{x = e.xAdvance, y = e.yAdvance}

(* clamp: the walk of a measured run never leaves RunPen (font_run_measure refused one that does), so
   the held end is never reached; the pen of the walk does not carry that in its type. *)
fn pen_held{v:int}(v: llint(v)):<> RunPen =
    if v < llint_sub(0LL, 1073741824LL) then
        ~1073741824
    else if v > 1073741824LL then
        1073741824
    else
        int_of_llint(v)

fn pen_sum(a: RunPen, b: GlyphCoord):<> RunPen =
    pen_held(llint_add(g1int2int_int_llint(a), g1int2int_int_llint(b)))

fn pen_diff(a: RunPen, b: GlyphCoord):<> RunPen =
    pen_held(llint_sub(g1int2int_int_llint(a), g1int2int_int_llint(b)))

implement font_run_origin(d, pen, p) =
    case+ d of
    | PositionLTR() => pen
    | PositionRTL() => @{x = pen_diff(pen.x, p.xAdvance), y = pen_diff(pen.y, p.yAdvance)}

implement font_run_next(d, pen, p) =
    case+ d of
    | PositionLTR() => @{x = pen_sum(pen.x, p.xAdvance), y = pen_sum(pen.y, p.yAdvance)}
    | PositionRTL() => @{x = pen_diff(pen.x, p.xAdvance), y = pen_diff(pen.y, p.yAdvance)}

implement font_run_quad(origin, p, scale, g, ink, x, baseline) = let
    val stretch = quad_ratio(scale.xPpem, scale.yPpem) * ink
in
    @{
        x = quad_finite(quad_finite(x)
            + n_i2d(origin.x) / 64.0
            + n_i2d(p.xOffset) / 64.0
            + n_i2d(g.bx) * stretch),
        y = quad_finite(quad_finite(baseline)
            - n_i2d(origin.y) / 64.0
            - n_i2d(p.yOffset) / 64.0
            - n_i2d(g.top) * ink),
        w = quad_finite(n_i2d(g.bw) * stretch),
        h = quad_finite(n_i2d(g.bh) * ink)
    }
end
