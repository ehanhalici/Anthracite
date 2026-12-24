(* FreeType parity fingerprint: glyphs of the given faces drawn by the raster path (the outline
   loaded at the size, its pixel box, the coverage written into the atlas) and printed with their
   bearings, box and every atlas byte of the box. The golden is not written from this output: it
   is generated with FreeType itself (tools/font/ft_parity_golden.py, freetype-py, FT_LOAD_RENDER
   | FT_LOAD_NO_HINTING), so the test holds the engine to FreeType's bytes without FreeType at run
   time. One section per face and size, then the face emboldened (FT_GlyphSlot_Embolden) at four
   sizes; gid= names a record by its code point (golden_check.py
   keeps every 64th verbatim and a SHA-256 over all of a section). The code points and sizes are
   the generator's.
   Arguments: name, file and set (latin or arabic) of each of five faces, as triples. *)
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
staload "data_font/raster/font_gray.sats"
staload "data_font/raster/font_decompose.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_metrics.sats"
staload "data_font/raster/private/font_outline_compound.sats"
staload "data_font/raster/private/font_embolden.sats"

(* A glyph as the face has it, or emboldened like FT_GlyphSlot_Embolden. *)
datatype Weight =
      WeightRegular
    | WeightBold

fn weigh(f: !Font, w: Weight, advance: Advance26): WeighedAdvance26 =
    case+ w of
    | WeightRegular() => advance
    | WeightBold() => outline_embolden(f, advance)

fun print_row{x,w,y:nat | x <= w; w <= 254; y < 254} .<w-x>. (
    f: !Font,
    x: int(x),
    w: int(w),
    y: int(y)
): void =
    if x >= w then
        ()
    else let
        val () = print!(" ", atlas_get(f, x, y))
    in
        print_row(f, x + 1, w, y)
    end

fun print_rows{y,w,h:nat | y <= h; w <= 254; h <= 254} .<h-y>. (
    f: !Font,
    y: int(y),
    w: int(w),
    h: int(h)
): void =
    if y >= h then
        ()
    else let
        val () = print!(" |")
        val () = print_row(f, 0, w, y)
    in
        print_rows(f, y + 1, w, h)
    end

fun print_bitmap(f: !Font, box: PixelBox): void = let
    val w = box.w
    val h = box.h
in
    if w < 1 then
        print!(" left=0 top=0 box=0x0 px")
    else if h < 1 then
        print!(" left=0 top=0 box=0x0 px")
    else let
        val () = font_outline_draw(f, box, 0, 0, w, h)
        val () = print!(" left=", box.left, " top=", box.top, " box=", w, "x", h, " px")
    in
        print_rows(f, 0, w, h)
    end
end

fun print_glyph(f: !Font, w: Weight, cp: Nat): void = let
    val gid = cmap_gid(f, cp)
in
    if gid = 0 then
        ()
    else let
        val advance = weigh(f, w, load_ttf_outline(f, gid, font_scale26(f)))
        val () = print!("gid=", cp, " adv=", advance)
        val () = print_bitmap(f, font_outline_box(f))
    in
        print_newline()
    end
end

fun print_range{n:nat} .<n>. (left: int(n), f: !Font, w: Weight, cp: Nat): void =
    if left = 0 then
        ()
    else let
        val () = print_glyph(f, w, cp)
    in
        print_range(left - 1, f, w, cp + 1)
    end

(* ASCII graphics, then the Turkish letters outside it. *)
fun print_latin(f: !Font, w: Weight): void = let
    val () = print_range(94, f, w, 33)
    val () = print_glyph(f, w, 231)
    val () = print_glyph(f, w, 287)
    val () = print_glyph(f, w, 305)
    val () = print_glyph(f, w, 246)
    val () = print_glyph(f, w, 351)
    val () = print_glyph(f, w, 252)
    val () = print_glyph(f, w, 199)
    val () = print_glyph(f, w, 286)
    val () = print_glyph(f, w, 304)
    val () = print_glyph(f, w, 214)
    val () = print_glyph(f, w, 350)
in
    print_glyph(f, w, 220)
end

(* The hamza, the Arabic letters alef .. yeh and the digits zero .. nine. *)
fun print_arabic(f: !Font, w: Weight): void = let
    val () = print_range(1, f, w, 1569)
    val () = print_range(26, f, w, 1575)
    val () = print_range(10, f, w, 1601)
in
    print_range(10, f, w, 1632)
end

fun print_set(f: !Font, w: Weight, set: string): void =
    if ieq(c_strcmp(set, "arabic"), 0) then
        print_arabic(f, w)
    else
        print_latin(f, w)

fun print_size(f: !Font, name: string, set: string, px: FontPx): void = let
    val () = font_set_px(f, px)
    val () = println!("section ", name, "_", px)
in
    print_set(f, WeightRegular(), set)
end

fun print_bold(f: !Font, name: string, set: string, px: FontPx): void = let
    val () = font_set_px(f, px)
    val () = println!("section ", name, "_bold_", px)
in
    print_set(f, WeightBold(), set)
end

fun print_sizes(f: !Font, name: string, set: string): void = let
    val () = print_size(f, name, set, 10)
    val () = print_size(f, name, set, 12)
    val () = print_size(f, name, set, 14)
    val () = print_size(f, name, set, 16)
    val () = print_size(f, name, set, 18)
    val () = print_size(f, name, set, 20)
    val () = print_size(f, name, set, 24)
    val () = print_size(f, name, set, 32)
    val () = print_size(f, name, set, 48)
    val () = print_bold(f, name, set, 12)
    val () = print_bold(f, name, set, 16)
    val () = print_bold(f, name, set, 24)
in
    print_bold(f, name, set, 32)
end

(* Every size of one face: 0 when it loads as a TrueType face, 1 otherwise. *)
fun print_face(name: string, path: string, set: string): int = let
    val f = font_open()
    val loaded = font_use_file(f, path)
    val errors: int =
        if not(loaded) then
            1
        else if font_outline_is_cff(f) then
            1
        else let
            val () = print_sizes(f, name, set)
        in
            0
        end
    val () = font_free(f)
in
    errors
end

fun face_at(k: Int): int =
    print_face(argument_at(3 * k + 1), argument_at(3 * k + 2), argument_at(3 * k + 3))

implement main0() =
    if ine(argument_count(), 16) then
        exit(2)
    else let
        val errors = face_at(0) + face_at(1) + face_at(2) + face_at(3) + face_at(4)
    in
        if igt(errors, 0) then exit(1) else ()
    end
