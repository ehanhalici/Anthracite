(* The style faces of the primary face: one glyph id of the embedded IBM Plex Mono Regular drawn at
   FaceRegular, FaceStrong (SemiBold), FaceItalic (Light Italic) and FaceLight (Light) through the
   real glyph path (font_glyph_id, the glyph cache and the atlas). For each glyph:
     - each style has its own cache entry and atlas cell, and Regular read again hits its own;
     - the Strong ink is greater than the Regular one, the Light ink smaller;
     - the Italic glyph leans right: the centre of mass of its upper half lies right of the one of
       its lower half;
     - the four advances are equal (the monospace cell and the layout do not change).
   Checked at 12, 16 and 24 px. Loading another primary face drops the style faces; loading the
   default again brings them back. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/private/font_storage.sats"

(* The ink of a glyph, and its x moments over the rows of its upper and its lower half. *)
typedef Ink = @{
    sum = double,
    upper = double,
    upper_x = double,
    lower = double,
    lower_x = double
}

(* The coverage at an atlas pixel; 0 outside the atlas. *)
fun cov(f: !Font, x: int, y: int): int = let
    val xi = airlock_int(x)
    and yi = airlock_int(y)
in
    if xi < 0 then
        0
    else if xi >= 1024 then
        0
    else if yi < 0 then
        0
    else if yi >= 1024 then
        0
    else
        atlas_get(f, xi, yi)
end

fun ink_cols{n:nat} .<n>. (left: int(n), f: !Font, g: gmet, r: int, c: int, acc: Ink): Ink =
    if left = 0 then
        acc
    else let
        val w = n_i2d(cov(f, g.x0 + c, g.y0 + r))
        val x = n_i2d(g.bx + c) + 0.5
        val upper = 2 * r < g.bh
        val next: Ink =
            if upper then
                @{
                    sum = acc.sum + w,
                    upper = acc.upper + w,
                    upper_x = acc.upper_x + w * x,
                    lower = acc.lower,
                    lower_x = acc.lower_x
                }
            else
                @{
                    sum = acc.sum + w,
                    upper = acc.upper,
                    upper_x = acc.upper_x,
                    lower = acc.lower + w,
                    lower_x = acc.lower_x + w * x
                }
    in
        ink_cols(left - 1, f, g, r, c + 1, next)
    end

fun ink_rows{n:nat} .<n>. (left: int(n), f: !Font, g: gmet, r: int, acc: Ink): Ink =
    if left = 0 then
        acc
    else let
        val w = airlock_int(g.bw)
        val row =
            if w >= 0 then
                ink_cols(w, f, g, r, 0, acc)
            else
                acc
    in
        ink_rows(left - 1, f, g, r + 1, row)
    end

fun ink(f: !Font, g: gmet): Ink = let
    val h = airlock_int(g.bh)
    val zero: Ink = @{sum = 0.0, upper = 0.0, upper_x = 0.0, lower = 0.0, lower_x = 0.0}
in
    if h >= 0 then
        ink_rows(h, f, g, 0, zero)
    else
        zero
end

(* The upper half's centre of mass right of the lower half's, in milli-pixels. *)
fun lean_milli(i: Ink): int =
    if i.upper > 0.0 andalso i.lower > 0.0 then
        n_d2i((i.upper_x / i.upper - i.lower_x / i.lower) * 1000.0)
    else
        0

fun read(f: !Font, r: !Rend, style: FaceStyle, gid: natLte(65535), errors: &Nat >> _): gmet = let
    var g: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off()}
    val status = font_glyph_id(f, r, GlyphPrimaryFace(), style, gid, g)
    val ready =
        case+ status of
        | GlyphRasterReady() => is_on(g.ok)
        | GlyphRasterDomain() => false
        | GlyphRasterUnavailable() => false
    val () = errors := errors + test_miss(ready)
in
    g
end

fun same_cell(a: gmet, b: gmet): bool = ieq(a.x0, b.x0) andalso ieq(a.y0, b.y0)

fun glyph(f: !Font, r: !Rend, cp: Nat, ppem: int): Nat = let
    var errors: Nat = 0
    val gid = cmap_gid(f, cp)
    val regular = read(f, r, FaceRegular(), gid, errors)
    val strong = read(f, r, FaceStrong(), gid, errors)
    val italic = read(f, r, FaceItalic(), gid, errors)
    val light = read(f, r, FaceLight(), gid, errors)
    val again = read(f, r, FaceRegular(), gid, errors)
    val ir = ink(f, regular)
    and is = ink(f, strong)
    and ii = ink(f, italic)
    and il = ink(f, light)
    val cells =
        same_cell(again, regular)
            andalso ieq(again.bw, regular.bw)
            andalso not(same_cell(strong, regular))
            andalso not(same_cell(italic, regular))
            andalso not(same_cell(light, regular))
            andalso not(same_cell(strong, italic))
            andalso not(same_cell(strong, light))
            andalso not(same_cell(italic, light))
    val heavier = ir.sum > 0.0 andalso is.sum > ir.sum
    val lighter = il.sum > 0.0 andalso il.sum < ir.sum
    val lean = lean_milli(ii)
    val leans = lean > 0 andalso lean > lean_milli(ir)
    val advance =
        ieq(regular.ax, strong.ax)
            andalso ieq(regular.ax, italic.ax)
            andalso ieq(regular.ax, light.ax)
    val () = println!(
        "event=glyph_style cp=",
        cp,
        " ppem=",
        ppem,
        " gid=",
        gid,
        " ink regular=",
        n_d2i(ir.sum),
        " strong=",
        n_d2i(is.sum),
        " italic=",
        n_d2i(ii.sum),
        " light=",
        n_d2i(il.sum),
        " italic_lean_milli=",
        lean,
        " regular_lean_milli=",
        lean_milli(ir),
        " advance=",
        regular.ax,
        "/",
        strong.ax,
        "/",
        italic.ax,
        "/",
        light.ax,
        " cells=",
        (if cells then "own" else "shared"): string
    )
in
    errors
        + test_miss(cells)
        + test_miss(heavier)
        + test_miss(lighter)
        + test_miss(leans)
        + test_miss(advance)
end

fun at_size(f: !Font, r: !Rend, ppem: FontPx): Nat = let
    val () = font_set_px(f, ppem)
in
    glyph(f, r, 111, ppem)
        + glyph(f, r, 73, ppem)
        + glyph(f, r, 72, ppem)
        + glyph(f, r, 100, ppem)
        + glyph(f, r, 110, ppem)
        + glyph(f, r, 101, ppem)
end

(* The three style faces come with the embedded default face. *)
fun style_faces(f: !Font): Nat =
    test_miss(font_has_style_face(f, StyleFaceStrong()))
        + test_miss(font_has_style_face(f, StyleFaceItalic()))
        + test_miss(font_has_style_face(f, StyleFaceLight()))

(* The style faces belong to the primary face they came with. *)
fun reloaded(f: !Font): Nat = let
    val other = font_use_face(f, "embedded:IBMPlexMono-Light", None_vt())
    val dropped =
        face_taken(other)
            andalso not(font_has_style_face(f, StyleFaceStrong()))
            andalso not(font_has_style_face(f, StyleFaceItalic()))
            andalso not(font_has_style_face(f, StyleFaceLight()))
    val again = font_load_embedded_default(f)
in
    test_miss(dropped) + test_miss(face_taken(again)) + style_faces(f)
end

fun styles(r: !Rend): Nat = let
    val f = font_open()
    val use = font_load_embedded_default(f)
    val () =
        println!("event=glyph_style_face loaded=", (if face_taken(use) then "1" else "0"): string)
    var errors: Nat = test_miss(face_taken(use))
    val () =
        if face_taken(use) then let
            val () = errors := errors + style_faces(f)
            val () = errors := errors + at_size(f, r, 12)
            val () = errors := errors + at_size(f, r, 16)
            val () = errors := errors + at_size(f, r, 24)
        in
            errors := errors + reloaded(f)
        end else
            ()
    val () = rend_flush(r)
    and () = font_free(f)
in
    errors
end

implement main0() = let
    val p = plat_open()
in
    if not(plat_ok(p)) then let
        val () = plat_close(p)
    in
        exit(1)
    end else let
        val r = rend_open()
        val () = rend_begin(r, 640, 480)
        val errors = styles(r)
        val () = println!("event=glyph_style_contracts errors=", errors)
        val () = rend_close(r)
        val () = plat_close(p)
    in
        if errors > 0 then exit(1) else ()
    end
end
