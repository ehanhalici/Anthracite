#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/sfnt/sfnt.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "font/text/run/font_run_render_contracts.sats"
staload "font/atlas/font_glyph_id_contracts.sats"
staload "font/resources/font_gl_airlock.sats"

fun paint(
    f: !Font,
    r: !Rend,
    face: FontGlyphFace,
    glyph: int,
    x: double,
    y: double,
    errors: &Nat >> _
): void = let
    val g = id_test_read(f, r, face, glyph, errors)
    val aw = n_i2d(font_atlas_w(f))
    and ah = n_i2d(font_atlas_h(f))
in
    rend_quad_pixels(
        r,
        font_tex(f),
        ShadeAlpha(),
        x + n_i2d(g.bx),
        y - n_i2d(g.top),
        n_i2d(g.bw),
        n_i2d(g.bh),
        n_i2d(g.x0) / aw,
        n_i2d(g.y0) / ah,
        n_i2d(iadd(g.x0, g.bw)) / aw,
        n_i2d(iadd(g.y0, g.bh)) / ah,
        col_white()
    )
end

fun origins(d: GlyphPositionDirection): @(double, double) =
    case+ d of
    | PositionLTR() => @(0.0, 700.0)
    | PositionRTL() => @(700.0, 0.0)

(* i walks the bytes; j = i mod 4 is the channel whose background value byte i is compared with. *)
fun ink{c,n,i,j:nat | j < 4} .<n>. (
    left: int(n),
    a: !BufN(c),
    i: int(i),
    j: int(j),
    acc: int
): int =
    if left = 0 then
        acc
    else if i < bufn_capacity(a) then (
        if j < bufn_capacity(a) then let
            val next = iadd(
                acc,
                if ieq(bufn_get(a, i), bufn_get(a, j)) then
                    0
                else
                    1
            )
        in
            if j = 3 then
                ink(left - 1, a, i + 1, 0, next)
            else
                ink(left - 1, a, i + 1, j + 1, next)
        end else
            iadd(acc, 1)
    ) else
        iadd(acc, 1)

(* Both images are WORD16_MODULUS bytes (128 x 128 x 4): one total range comparison replaces the
   per-byte dynamic reads; the result is 0 (equal) or 1 (some byte differs). *)
implement run_render_test_compare(a, b) =
    if buf_set_len_checked(a, WORD16_MODULUS) then (
        if buf_set_len_checked(b, WORD16_MODULUS) then (
            if buf_range_eq(a, 0, b, 0, WORD16_MODULUS) then
                0
            else
                1
        ) else
            1
    ) else
        1

implement run_render_test_reference(f, r, p, face, d, errors) = let
    val a = glyph_position_query(p, 0)
    and c = glyph_position_query(p, 1)
    val @(x0, x1) = origins(d)
    val () = rend_begin(r, 640, 480)
    val () = paint(f, r, face, a.core.glyph, 50.25 + (x0 + 31.0) / 64.0, 72.5 - 17.0 / 64.0, errors)
    val () = paint(f, r, face, c.core.glyph, 50.25 + (x1 - 11.0) / 64.0, 72.5 + 9.0 / 64.0, errors)
    val () = rend_flush(r)
    val b = buf_make(WORD16_MODULUS)
    val () = font_gl_read_pixels(b, 128, 128)
    val bi = buf_index_open(b)
    val () =
        if igt(ink(WORD16_MODULUS, bi, 0, 0, 0), 0) then
            ()
        else
            errors := (errors + (1))
in
    buf_index_close(bi)
end
