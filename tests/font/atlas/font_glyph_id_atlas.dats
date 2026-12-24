#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
#include "support/test_font_files.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "airlock.sats"
staload "flag.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "core_render/render.sats"
staload "font/atlas/font_glyph_id_contracts.sats"
staload "foundation/palette.sats"
staload "data_font/private/font_storage.sats"
staload "font/resources/font_gl_airlock.sats"

fun draw(f: !Font, r: !Rend, g: gmet): void = let
    val w = n_i2d(font_atlas_w(f))
    and h = n_i2d(font_atlas_h(f))
in
    rend_quad(
        r,
        font_tex(f),
        ShadeAlpha(),
        20,
        20,
        g.bw,
        g.bh,
        n_i2d(g.x0) / w,
        n_i2d(g.y0) / h,
        n_i2d((g.x0 + g.bw)) / w,
        n_i2d((g.y0 + g.bh)) / h,
        col_white()
    )
end

(* One RGBA pixel of b at pixel index i against the 1x1 background pixel; a short buffer counts as changed. *)
fun pixel_differs{c,d,i:nat}(b: !BufN(c), bg: !BufN(d), i: int(i)): bool =
    if 4 * i + 4 <= bufn_capacity(b) then (
        if bufn_capacity(bg) >= 4 then
            ine(bufn_get(b, 4 * i), bufn_get(bg, 0))
                orelse ine(bufn_get(b, 4 * i + 1), bufn_get(bg, 1))
                orelse ine(bufn_get(b, 4 * i + 2), bufn_get(bg, 2))
                orelse ine(bufn_get(b, 4 * i + 3), bufn_get(bg, 3))
        else
            true
    ) else
        true

fun changed{c,d,n,i:nat} .<n>. (
    left: int(n),
    b: !BufN(c),
    bg: !BufN(d),
    i: int(i),
    found: Nat
): Nat =
    if left = 0 then
        found
    else let
        val different = pixel_differs(b, bg, i)
    in
        changed(left - 1, b, bg, i + 1, found + test_miss(not(different)))
    end

(* A negative pixel count yields no ink, which the caller counts as an error. *)
fun changed_checked{c,d:nat}(count: int, b: !BufN(c), bg: !BufN(d)): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then changed(n, b, bg, 0, 0) else 0
end

fun reference(f: !Font, r: !Rend, g: gmet, errors: &Nat >> _): Buf = let
    val b = buf_make(airlock_int((g.bw * g.bh) * 4))
    val background = buf_make(4)
    val () = rend_begin(r, 640, 480)
    and () = font_gl_read_pixels(background, 1, 1)
    val () = draw(f, r, g)
    and () = rend_flush(r)
    val () = font_gl_read_pixels(b, g.bw, g.bh)
    val bi = buf_index_open(b)
    and bgi = buf_index_open(background)
    val ink = changed_checked(g.bw * g.bh, bi, bgi)
    val () = if igt(ink, 0) then () else errors := errors + 1
    val () = bufn_free(bgi)
in
    buf_index_close(bi)
end

fun overflow(f: !Font, r: !Rend, g: gmet, errors: &Nat >> _): Buf = let
    val b = buf_make(airlock_int((g.bw * g.bh) * 4))
    val () = rend_begin(r, 640, 480)
    and () = draw(f, r, g)
    val () = font_set_pen_x(f, font_atlas_w(f) - 1)
    and () = font_set_pen_y(f, font_atlas_h(f) - 1)
    and () = font_set_row_h(f, 1)
    val next = id_test_read(f, r, GlyphPrimaryFace(), cmap_gid(f, 66), errors)
    val () =
        if igt(next.bw, 0) andalso igt(next.bh, 0) then
            ()
        else
            errors := errors + 1
    val () = font_gl_read_pixels(b, g.bw, g.bh)
in
    b
end

fun compare{c,d,n,i:nat} .<n>. (left: int(n), a: !BufN(c), b: !BufN(d), i: int(i), acc: Nat): Nat =
    if left = 0 then
        acc
    else if i < bufn_capacity(a) then (
        if i < bufn_capacity(b) then
            compare(left - 1, a, b, i + 1, (acc + test_miss(ieq(bufn_get(a, i), bufn_get(b, i)))))
        else
            (acc + 1)
    ) else
        (acc + 1)

implement id_test_atlas(r, path) = let
    val f = font_open()
    val loaded = font_use_file(f, path)
    var errors: Nat = 0
    val g = id_test_read(f, r, GlyphPrimaryFace(), cmap_gid(f, 65), errors)
    val expected = reference(f, r, g, errors)
    and actual = overflow(f, r, g, errors)
    val ei = buf_index_open(expected)
    and ai = buf_index_open(actual)
    val () = errors := errors + compare(bufn_capacity(ei), ei, ai, 0, 0)
    val () =
        if loaded andalso igt(g.bw, 0) andalso igt(g.bh, 0) then
            ()
        else
            errors := errors + 1
    val () = bufn_free(ei)
    and () = bufn_free(ai)
    val () = rend_flush(r)
    and () = font_free(f)
in
    errors
end
