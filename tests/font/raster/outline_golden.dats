(* Outline fingerprint: every glyph of each vendored face (DejaVu Sans Mono, Noto Naskh Arabic,
   Noto Emoji, all TrueType glyf; the emoji face at its default instance) decoded by the raster
   loader at unit scale (65536: FT_MulFix keeps font units, FT_LOAD_NO_SCALE), printed in font
   units as FreeType's loader leaves them, the left phantom point on the origin: point count,
   contour ends and every point (x, y, on-curve).
   golden_check.py keeps every 64th glyph verbatim plus a SHA-256 over all glyph lines of each
   face (section), so a change in any glyph changes the golden; nothing here rewrites it.
   Arguments: name and file of each face, as pairs. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "data_font/resources/font.sats"
#include "support/test_font_files.hats"
staload "data_font/private/font_storage.sats"
staload "data_font/raster/private/font_outline_compound.sats"

fun print_ends{i,r:nat | i + r <= CONTOUR_CAP} .<r>. (left: int(r), f: !Font, i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = print!(" ", end_get(f, i))
    in
        print_ends(left - 1, f, i + 1)
    end

fun print_points{i,r:nat | i + r <= POINT_LIMIT} .<r>. (left: int(r), f: !Font, i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = print!(" ", pt_x(f, i), ",", pt_y(f, i), ",", pt_on(f, i))
    in
        print_points(left - 1, f, i + 1)
    end

fun print_glyph{g:nat}(f: !Font, gid: int(g)): void = let
    val _ = load_ttf_outline(f, gid, g1int2int_int_llint(65536))
    val np = font_get_point_count(f)
    val nc = font_get_contour_count(f)
    val () = print!("gid=", gid, " points=", np, " contours=", nc, " ends")
    val () = print_ends(nc, f, 0)
    val () = print!(" pts")
    val () = print_points(np, f, 0)
in
    print_newline()
end

fun print_glyphs{r,g:nat} .<r>. (left: int(r), f: !Font, gid: int(g)): void =
    if left = 0 then
        ()
    else let
        val () = print_glyph(f, gid)
    in
        print_glyphs(left - 1, f, gid + 1)
    end

(* Every glyph of one face: 0 when it loads as a TrueType face, 1 otherwise. *)
fun print_face(name: string, path: string): int = let
    val f = font_open()
    val loaded = font_use_file(f, path)
    val n = airlock_int(font_get_glyph_count(f))
    val () = println!("section ", name)
    val () = println!("face units=", font_get_units(f), " glyphs=", n)
    val errors: int =
        if n < 0 then
            1
        else if not(loaded) then
            1
        else if font_outline_is_cff(f) then
            1
        else let
            val () = print_glyphs(n, f, 0)
        in
            0
        end
    val () = font_free(f)
    val () =
        if igt(errors, 0) then
            println!("event=outline_golden face=", name, " status=rejected")
        else
            ()
in
    errors
end

fun faces{r:nat} .<r>. (left: int(r), i: Int, errors: int): int =
    if left = 0 then
        errors
    else
        faces(left - 1, i + 2, errors + print_face(argument_at(i), argument_at(i + 1)))

implement main0() = let
    val pairs = airlock_int(argument_count() / 2)
in
    if pairs < 1 then
        exit(2)
    else if ine(argument_count(), 1 + 2 * pairs) then
        exit(2)
    else if igt(faces(pairs, 1, 0), 0) then
        exit(1)
    else
        ()
end
