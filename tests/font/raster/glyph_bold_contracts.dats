(* Synthetic bold: a glyph of a face with no style faces (a fallback face: here the symbol face,
   beside the embedded IBM Plex Mono primary with its style faces) rasterized regular and strong at
   the same size, through the real glyph path (font_glyph_id, the glyph cache and the atlas). For
   each glyph the strong one must
     - carry more ink than the regular one, and cover nearly fully (at least 240) every pixel the
       regular one covers fully;
     - grow as FreeType's FT_GlyphSlot_Embolden grows it: its centre of mass right of the regular
       one's by at most the stroke (an em over 24) horizontally, within half a pixel of the grid,
       and within a pixel vertically (the exact bytes are FreeType's: ft_parity_golden);
     - advance as FreeType's emboldened glyph does: its 26.6 advance plus the stroke, rounded to
       whole pixels; the stroke is below a pixel up to 24 px, so the regular advance or a pixel more;
     - have its own cache entry and atlas cell, while the regular glyph read again hits its entry;
   and the italic and light glyphs of that face are the regular one (its cache entry and cell).
   Arguments: face files, each loaded as the symbol face and checked at 12, 16 and 24 px.
   An ASCII picture of each pair is printed with `show` as the first argument. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "gfx/gfx.sats"
#include "support/test_window.hats"
staload "data_font/resources/font.sats"
#include "support/test_font_files.hats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/raster/private/font_embolden.sats"

typedef Ink = @{
    sum = double,
    mx = double,
    my = double,
    full = int,
    kept = int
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

(* The coverage of glyph g at the pen-relative pixel (px, row below the top py); 0 off its box. *)
fun cov_at(f: !Font, g: gmet, px: int, py: int): int = let
    val c = px - g.bx
    and r = g.top - py
in
    if c >= 0 andalso c < g.bw andalso r >= 0 andalso r < g.bh then
        cov(f, g.x0 + c, g.y0 + r)
    else
        0
end

(* A fully covered pixel of the regular glyph stays at least this covered in the strong one.
   FT_Outline_EmboldenXY moves a point by half the strength plus its bisector shift, and on a curve
   that shift does not cancel the half strength exactly: an inner edge can step inward by a few
   1/64 px. FreeType's own emboldening of DejaVu Sans Mono leaves 251 (o at 16 px), 254 (l), 252
   and 249 (m), 241, 254 and 244 (o) and 253 (O at 24 px) of such pixels. *)
#define KEPT_MIN 240

(* Ink of the regular glyph a, column by column of row r; kept counts its fully covered pixels that
   the strong glyph b covers at least KEPT_MIN. *)
fun ink_cols{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    a: gmet,
    b: gmet,
    r: int,
    c: int,
    acc: Ink
): Ink =
    if left = 0 then
        acc
    else let
        val v = cov(f, a.x0 + c, a.y0 + r)
        val w = n_i2d(v)
        val px = a.bx + c
        and py = a.top - r
        val full = v >= 255
        val kept = full andalso cov_at(f, b, px, py) >= KEPT_MIN
    in
        ink_cols(
            left - 1,
            f,
            a,
            b,
            r,
            c + 1,
            @{
                sum = acc.sum + w,
                mx = acc.mx + w * (n_i2d(px) + 0.5),
                my = acc.my + w * (n_i2d(py) - 0.5),
                full = (acc.full + test_miss(not full)),
                kept = (acc.kept + test_miss(not kept))
            }
        )
    end

fun ink_rows{n:nat} .<n>. (left: int(n), f: !Font, a: gmet, b: gmet, r: int, acc: Ink): Ink =
    if left = 0 then
        acc
    else let
        val w = airlock_int(a.bw)
        val row =
            if w >= 0 then
                ink_cols(w, f, a, b, r, 0, acc)
            else
                acc
    in
        ink_rows(left - 1, f, a, b, r + 1, row)
    end

fun ink(f: !Font, a: gmet, b: gmet): Ink = let
    val h = airlock_int(a.bh)
    val zero: Ink = @{sum = 0.0, mx = 0.0, my = 0.0, full = 0, kept = 0}
in
    if h >= 0 then
        ink_rows(h, f, a, b, 0, zero)
    else
        zero
end

fun dabs(v: double): double = if v < 0.0 then ~v else v

(* ---- an ASCII picture of the pair (show mode) ---- *)
fun shade(v: int): string =
    if v >= 192 then
        "#"
    else if v >= 96 then
        "+"
    else if v >= 24 then
        "."
    else
        " "

fun show_cols{n:nat} .<n>. (left: int(n), f: !Font, g: gmet, px: int, py: int): void =
    if left = 0 then
        ()
    else let
        val () = print!(shade(cov_at(f, g, px, py)))
    in
        show_cols(left - 1, f, g, px + 1, py)
    end

fun show_rows{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    a: gmet,
    b: gmet,
    x0: int,
    w: int,
    py: int
): void =
    if left = 0 then
        ()
    else let
        val n = airlock_int(w)
        val () = if n >= 0 then show_cols(n, f, a, x0, py) else ()
        val () = print!(" | ")
        val () = if n >= 0 then show_cols(n, f, b, x0, py) else ()
        val () = print_newline()
    in
        show_rows(left - 1, f, a, b, x0, w, py - 1)
    end

fun show(f: !Font, a: gmet, b: gmet): void = let
    val x0 = min(0, b.bx)
    and x1 = max(a.ax, b.bx + b.bw)
    val top = max(a.top, b.top) + 1
    val bottom = min(a.top - a.bh, b.top - b.bh) - 1
    val rows = airlock_int(top - bottom)
in
    if rows >= 0 then
        show_rows(rows, f, a, b, x0, x1 - x0, top)
    else
        ()
end

(* ---- one glyph ---- *)
fun read(f: !Font, r: !Rend, style: FaceStyle, gid: natLte(65535), errors: &Nat >> _): gmet = let
    var g: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off()}
    val status = font_glyph_id(f, r, GlyphSymbolFace(), style, gid, g)
    val ready =
        case+ status of
        | GlyphRasterReady() => is_on(g.ok)
        | GlyphRasterDomain() => false
        | GlyphRasterUnavailable() => false
    val () = errors := errors + test_miss(ready)
in
    g
end

(* A test size as a font size (the sizes here are 12, 16 and 24). *)
fn ppem_of(ppem: int): FontPx = let
    val p = airlock_int(ppem)
in
    (* clamp: the test sizes are 12, 16 and 24, inside 0 .. 96; the hold never acts *)
    if p < 0 then 0 else if p > 96 then 96 else p
end

fun pair(f: !Font, r: !Rend, cp: Nat, ppem: int, pictures: bool): Nat = let
    var errors: Nat = 0
    (* The symbol face's own character map: it is installed while its glyph is looked up. *)
    val () = swap_sy(f)
    val gid = cmap_gid(f, cp)
    val () = swap_sy(f)
    val a = read(f, r, FaceRegular(), gid, errors)
    val b = read(f, r, FaceStrong(), gid, errors)
    val again = read(f, r, FaceRegular(), gid, errors)
    val italic = read(f, r, FaceItalic(), gid, errors)
    val light = read(f, r, FaceLight(), gid, errors)
    val ra = ink(f, a, b)
    val rb = ink(f, b, a)
    val cxa = ra.mx / ra.sum
    and cya = ra.my / ra.sum
    val cxb = rb.mx / rb.sum
    and cyb = rb.my / rb.sum
    val more = ra.sum > 0.0 andalso rb.sum > ra.sum
    val kept = ieq(ra.kept, ra.full)
    (* FreeType's FT_Outline_EmboldenXY moves every point by half the strength plus its bisector
       shift: the left edges stay, the right edges move by the strength, so the centre moves right by
       about half the strength, never past the whole strength (half a pixel of grid allowed either
       way). Vertically the centre also moves with the shape: a dot or a serif gains more ink than
       the rest, so only a whole pixel is allowed there. *)
    val stroke = g0int2float_int_double(bold_strength26(ppem_of(ppem))) / 64.0
    val centred = cxb - cxa >= ~0.5 andalso cxb - cxa <= stroke + 0.5 andalso dabs(cyb - cya) <= 1.0
    val advance = b.ax >= a.ax andalso b.ax <= a.ax + 1
    val wider = b.bw >= a.bw andalso b.bh >= a.bh
    val cached =
        ieq(again.x0, a.x0)
            andalso ieq(again.y0, a.y0)
            andalso ieq(again.bw, a.bw)
            andalso (ine(b.x0, a.x0) orelse ine(b.y0, a.y0))
    val shared =
        ieq(italic.x0, a.x0)
            andalso ieq(italic.y0, a.y0)
            andalso ieq(light.x0, a.x0)
            andalso ieq(light.y0, a.y0)
    val () = println!(
        "event=glyph_bold cp=",
        cp,
        " ppem=",
        ppem,
        " ink=",
        n_d2i(ra.sum),
        "->",
        n_d2i(rb.sum),
        " full_kept=",
        ra.kept,
        "/",
        ra.full,
        " dx_milli=",
        n_d2i((cxb - cxa) * 1000.0),
        " dy_milli=",
        n_d2i((cyb - cya) * 1000.0),
        " advance=",
        a.ax,
        "/",
        b.ax,
        " origin=",
        a.bx,
        ",",
        a.top,
        "->",
        b.bx,
        ",",
        b.top,
        " box=",
        a.bw,
        "x",
        a.bh,
        "->",
        b.bw,
        "x",
        b.bh
    )
    val () = if pictures then show(f, a, b) else ()
in
    errors
        + test_miss(more)
        + test_miss(kept)
        + test_miss(centred)
        + test_miss(advance)
        + test_miss(wider)
        + test_miss(cached)
        + test_miss(shared)
end

fun at_size(f: !Font, r: !Rend, ppem: FontPx, pictures: bool): Nat = let
    val () = font_set_px(f, ppem)
in
    pair(f, r, 105, ppem, pictures)
        + pair(f, r, 108, ppem, pictures)
        + pair(f, r, 109, ppem, pictures)
        + pair(f, r, 111, ppem, pictures)
        + pair(f, r, 101, ppem, pictures)
        + pair(f, r, 72, ppem, pictures)
        + pair(f, r, 79, ppem, pictures)
end

(* The stroke in 26.6: FreeType's x_ppem * 0x0AAA / 1024, an em over 24 with no bounds. *)
fun strength(): Nat =
    test_miss(ieq(bold_strength26(8), 21))
        + test_miss(ieq(bold_strength26(16), 42))
        + test_miss(ieq(bold_strength26(24), 63))
        + test_miss(ieq(bold_strength26(96), 255))

fun face(r: !Rend, path: string, pictures: bool): Nat = let
    val f = font_open()
    val primary = font_load_embedded_default(f)
    val styled = font_has_style_face(f, StyleFaceStrong())
    val loaded = face_taken(primary) andalso styled andalso font_use_symbol_file(f, path)
    val () = println!("event=glyph_bold_face loaded=", (if loaded then "1" else "0"): string)
    var errors: Nat = test_miss(loaded)
    val () =
        if loaded then let
            val () = errors := errors + at_size(f, r, 12, pictures)
            val () = errors := errors + at_size(f, r, 16, pictures)
        in
            errors := errors + at_size(f, r, 24, pictures)
        end else
            ()
    val () = rend_flush(r)
    and () = font_free(f)
in
    errors
end

fun faces{n,i:nat | i <= n} .<n-i>. (
    r: !Rend,
    n: int(n),
    i: int(i),
    pictures: bool,
    acc: Nat
): Nat =
    if i >= n then
        acc
    else
        faces(r, n, i + 1, pictures, acc + face(r, argument_at(i), pictures))

fun with_display(first: int, pictures: bool): int =
    case+ test_window_open() of
    | ~TestWindowNone() => 1
    | ~TestWindowOpen(p, r) => let
            val () = rend_begin(r, 640, 480)
            val n = airlock_int(argument_count())
            val i = airlock_int(first)
            val errors: int =
                if i < 0 then
                    1
                else if i >= n then
                    1
                else
                    faces(r, n, i, pictures, strength())
            val () = print_string("event=glyph_bold_contracts errors=")
            val () = print_int(errors)
            val () = print_newline()
            val () = test_window_close(p, r)
        in
            errors
        end

implement main0() =
    if ilt(argument_count(), 2) then
        exit(2)
    else if ieq(c_strcmp(argument_at(1), "show"), 0) then (
        if igt(with_display(2, true), 0) then
            exit(1)
        else
            ()
    ) else if igt(with_display(1, false), 0) then
        exit(1)
    else
        ()
