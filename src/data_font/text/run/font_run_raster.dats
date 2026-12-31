#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "os/cstr.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/private/font_run_work.sats"
staload "data_font/private/font_math.sats"
staload "data_font/private/font_metrics.sats"
staload "foundation/screen_fit.sats"

(* The edge of the screen's pixel nearest to a place, fine of them to a pixel of the program. *)
fn on_screen(at: double, fine: double):<> double = n_floor(at * fine + 0.5) / fine

fn quad(
    f: !Font,
    r: !Rend,
    g: gmet,
    scale: GlyphScale,
    origin: FontRunPen,
    p: GlyphPosition,
    x: double,
    y: double,
    c: uint
):<1> void =
    if g.bw = 0 orelse g.bh = 0 then
        ()
    else let
        val box = font_run_quad(origin, p, scale, g, font_ink_pixel(f), x, y)
        val snap = scale.xPpem = scale.yPpem andalso x = n_floor(x) andalso y = n_floor(y)
        val fine = density_ratio(font_get_density(f))
        val qx = if snap then on_screen(box.x, fine) else box.x
        val qy = if snap then on_screen(box.y, fine) else box.y
    in
        rend_quad_pixels(
            r,
            font_tex(f),
            ShadeAlpha(),
            qx,
            qy,
            box.w,
            box.h,
            font_ratio(g.x0, font_atlas_w(f)),
            font_ratio(g.y0, font_atlas_h(f)),
            font_ratio(g.x0 + g.bw, font_atlas_w(f)),
            font_ratio(g.y0 + g.bh, font_atlas_h(f)),
            c
        )
    end

implement font_run_raster(f, r, face, style, glyph, scale, origin, p, x, y, c) = let
    var g: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off()}
    val status = font_glyph_id(f, r, face, style, glyph, g)
in
    case+ status of
    | GlyphRasterUnavailable() => FontRunRaster()
    | GlyphRasterDomain() => FontRunFace()
    | GlyphRasterReady() =>
        if is_off(g.ok) then
            FontRunRaster()
        else let
            val () = quad(f, r, g, scale, origin, p, x, y, c)
        in
            FontRunReady()
        end
end
