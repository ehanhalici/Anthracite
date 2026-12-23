(* FreeType parity over synthetic faces: the outlines our loaders decode, compared with a golden
   written by FreeType itself (tools/font/ft_parity_golden.py, FT_LOAD_NO_HINTING). The faces are built here byte by byte, so the repository holds no foreign
   font, and cover what no vendored face has. A section per face and size; a record names its glyph
   by index and lists the advance, the contour ends and the points (26.6, on the curve 1, conic 0,
   cubic 2).
   Arguments: where the faces are written, one path for each in the order of golden_faces; or
   refused and one path: the glyphs FreeType refuses too, and those we alone do (random, a matrix
   that enlarges past every glyph), each with the line that says why. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "./../../support/test_bytes.hats"
staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "os/fs_buf.sats"
staload "os/cstr.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "core_runtime/work_publish.sats"
#include "support/test_font_files.hats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/raster/font_gray.sats"
staload "data_font/raster/font_decompose.sats"
staload "data_font/private/font_metrics.sats"
staload "data_font/raster/private/font_outline_compound.sats"
staload "data_font/raster/private/font_outline_cff.sats"
#include "font/raster/synthetic_sfnt.hats"
#include "font/raster/outline_print.hats"
#include "font/raster/synthetic_cff.hats"
#include "font/raster/synthetic_cff_faces.hats"

(* ---- the TrueType face: placed components ---- *)
#define COMPOUND_GLYPHS 7
(* The fixed tables behind the directory of seven tables; maxp 1.0, glyf and
   loca follow them. *)
#define COMPOUND_TABLES_AT 124
#define COMPOUND_MAXP_AT 328
#define COMPOUND_GLYF_AT 360

(* Component flags: word arguments that are offsets, more components, a 2x2 matrix, and the offset
   scaled by it. *)
#define PLACED 3
#define MORE_COMPONENTS 32
#define TWO_BY_TWO 128
#define OFFSET_SCALED 2048

fun put_box(b: &Buf >> _, x0: int, y0: int, x1: int, y1: int): void = let
    val () = put16(b, x0)
    val () = put16(b, y0)
    val () = put16(b, x1)
in
    put16(b, y1)
end

(* gid 1: one contour (100,0) (500,0) (500,700) (100,300), every coordinate a word. *)
fun plain_glyph(b: &Buf >> _): void = let
    val () = put16(b, 1)
    val () = put_box(b, 100, 0, 500, 700)
    val () = put16(b, 3)
    val () = put16(b, 0)
    val () = put32(b, 16843009)
    val () = put16(b, 100)
    val () = put16(b, 400)
    val () = put16(b, 0)
    val () = put16(b, ~400)
    val () = put16(b, 0)
    val () = put16(b, 0)
    val () = put16(b, 700)
in
    put16(b, ~400)
end

(* A component of gid 1 moved by (dx, dy) under the F2Dot14 matrix (xx, yx, xy, yy). *)
fun placed_plain(
    b: &Buf >> _,
    flags: int,
    dx: int,
    dy: int,
    xx: int,
    yx: int,
    xy: int,
    yy: int
): void = let
    val () = put16(b, flags + PLACED + TWO_BY_TWO)
    val () = put16(b, 1)
    val () = put16(b, dx)
    val () = put16(b, dy)
    val () = put16(b, xx)
    val () = put16(b, yx)
    val () = put16(b, xy)
in
    put16(b, yy)
end

fun compound_head(b: &Buf >> _): void = let
    val () = put16(b, ~1)
in
    put_box(b, 40, 0, 500, 700)
end

(* gid 2: turned by 30 degrees and enlarged by a quarter, its offset scaled; gid 3: a slanted part over a plain one, each
   offset scaled; gid 4: gid 2 with its offset as written; gid 5: a mirrored, stretched part with a
   negative offset; gid 6: a quarter turn, whose rows lie on the axes. *)
fun compound_glyph(k: int, b: &Buf >> _): void =
    if k = 0 then
        ()
    else if k = 1 then
        plain_glyph(b)
    else let
        val () = compound_head(b)
    in
        if k = 2 then
            placed_plain(b, OFFSET_SCALED, 200, ~150, 17736, 10240, ~10240, 17736)
        else if k = 3 then let
            val () = placed_plain(b, OFFSET_SCALED + MORE_COMPONENTS, 7, 9, 16384, 0, 0, 16384)
        in
            placed_plain(b, OFFSET_SCALED, 300, 411, 16384, 0, 4096, 16384)
        end else if k = 4 then
            placed_plain(b, 0, 200, ~150, 17736, 10240, ~10240, 17736)
        else if k = 5 then
            placed_plain(b, OFFSET_SCALED, ~333, 277, ~32768, 24576, ~20480, 12288)
        else
            placed_plain(b, OFFSET_SCALED, 550, 60, 0, 16384, ~16384, 0)
    end

fun compound_length(k: int): int = let
    var t: Buf = buf_make(64)
    val () = compound_glyph(k, t)
    val len = buf_len(t)
    val () = buf_free(t)
in
    len
end

fun compound_glyf{r:nat} .<r>. (left: int(r), k: int, b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = compound_glyph(k, b)
    in
        compound_glyf(left - 1, k + 1, b)
    end

(* The short loca: half of each glyph's start, and half of the end. *)
fun compound_loca{r:nat} .<r>. (left: int(r), k: int, at: int, b: &Buf >> _): void = let
    val () = put16(b, at / 2)
in
    if left = 0 then
        ()
    else
        compound_loca(left - 1, k + 1, at + compound_length(k), b)
end

(* maxp 1.0: the points and contours of a glyph and of a compound, one zone, two components of
   one level. *)
fun compound_maxp(b: &Buf >> _): void = let
    val () = put32(b, WORD16_MODULUS)
    val () = put16(b, COMPOUND_GLYPHS)
    val () = put16(b, 4)
    val () = put16(b, 1)
    val () = put16(b, 8)
    val () = put16(b, 2)
    val () = put16(b, 1)
    val () = put_zeros(12, b)
    val () = put16(b, 2)
in
    put16(b, 1)
end

fun compound_face(): Buf = let
    var glyf: Buf = buf_make(256)
    val () = compound_glyf(COMPOUND_GLYPHS, 0, glyf)
    val loca_at = COMPOUND_GLYF_AT + buf_len(glyf)
    var b: Buf = buf_make(512)
    val () = put32(b, WORD16_MODULUS)
    val () = put16(b, 7)
    val () = put16(b, 64)
    val () = put16(b, 2)
    val () = put16(b, 48)
    val () = table_record(b, 1668112752, COMPOUND_TABLES_AT + SFNT_CMAP_IN, 48) (* cmap *)
    val () = table_record(b, 1735162214, COMPOUND_GLYF_AT, buf_len(glyf)) (* glyf *)
    val () = table_record(b, 1751474532, COMPOUND_TABLES_AT + SFNT_HEAD_IN, 54) (* head *)
    val () = table_record(b, 1751672161, COMPOUND_TABLES_AT + SFNT_HHEA_IN, 36) (* hhea *)
    val () =
        table_record(b, 1752003704, COMPOUND_TABLES_AT + SFNT_HMTX_IN, SFNT_HMTX_BYTES) (* hmtx *)
    val () = table_record(b, 1819239265, loca_at, 2 * COMPOUND_GLYPHS + 2) (* loca *)
    val () = table_record(b, 1835104368, COMPOUND_MAXP_AT, 32) (* maxp *)
    val () = sfnt_cmap(b)
    val () = sfnt_metrics_tables(b)
    val () = compound_maxp(b)
    val () = append_owned(b, glyf)
    val () = compound_loca(COMPOUND_GLYPHS, 0, 0, b)
in
    b
end

(* ---- printing ---- *)
fun load_outline{g:nat}(f: !Font, gid: int(g)): Advance26 =
    if font_outline_is_cff(f) then
        load_cff_outline(f, gid, font_scale26(f))
    else
        load_ttf_outline(f, gid, font_scale26(f))

fun print_glyph{g:nat}(f: !Font, gid: int(g)): void = let
    val advance = load_outline(f, gid)
    val () = font_work_publish(f)
    val () = print!("gid=", gid, " adv=", advance, " ends")
    val () = print_ends(font_get_contour_count(f), f, 0)
    val () = print!(" pts")
    val () = print_points(font_get_point_count(f), f, 0)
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

fun print_size(f: !Font, name: string, glyphs: Nat, px: FontPx): void = let
    val () = font_set_px(f, px)
    val () = println!("section ", name, "_", px)
in
    print_glyphs(glyphs, f, 0)
end

(* The face at path at three sizes: 0 when it loads, 1 otherwise. *)
fun print_face(path: string, name: string): int = let
    val f = font_open()
    val loaded = font_use_file(f, path)
    val n = airlock_int(font_get_glyph_count(f))
    val errors: int =
        if n < 1 then
            1
        else if not(loaded) then
            1
        else let
            val () = print_size(f, name, n, 12)
            val () = print_size(f, name, n, 31)
            val () = print_size(f, name, n, 48)
        in
            0
        end
    val () = font_free(f)
in
    errors
end

fun print_fixture(path: string, name: string, image: Buf): int = let
    val wrote = fs_write_buf(path, image, buf_len(image))
    val () = buf_free(image)
in
    if wrote = 1 then print_face(path, name) else 1
end

(* The faces of the golden, in the order of SYNTHETIC_FACES in tools/font/ft_parity_golden.py. *)
fun golden_faces(): int =
    print_fixture(c_argv(1), "compound", compound_face())
        + print_fixture(c_argv(2), "cff", parity_named(MatrixNone(), ParityGlyphs(), PARITY_GLYPHS))
        + print_fixture(
            c_argv(3),
            "cff_slanted",
            parity_named(MatrixSlanted(), ParityGlyphs(), PARITY_GLYPHS)
        )
        + print_fixture(
            c_argv(4),
            "cff_turned",
            parity_named(MatrixTurned(), ParityGlyphs(), PARITY_GLYPHS)
        )
        + print_fixture(
            c_argv(5),
            "cff_coarse",
            parity_named(MatrixCoarse(), ParityGlyphs(), PARITY_GLYPHS)
        )
        + print_fixture(c_argv(6), "cid_joined", parity_keyed(MatrixUsual(), FontDicts()))
        + print_fixture(c_argv(7), "cid_slanted", parity_keyed(MatrixSlanted(), FontDicts()))
        + print_fixture(c_argv(8), "cid_alone", parity_keyed(MatrixNone(), FontDictsAlone()))

fun refused_faces(path: string): int =
    print_fixture(path, "refused", parity_named(MatrixNone(), RefusedGlyphs(), REFUSED_GLYPHS))
        + print_fixture(path, "unusable", parity_named(MatrixUnusable(), ParityGlyphs(), 2))

implement main0() =
    if ieq(c_argc(), 9) then
        (if igt(golden_faces(), 0) then exit(1) else ())
    else if ieq(c_argc(), 3) then (
        if igt(refused_faces(c_argv(2)), 0) then
            exit(1)
        else
            ()
    ) else
        exit(2)
