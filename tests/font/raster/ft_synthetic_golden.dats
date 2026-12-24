(* FreeType parity over synthetic faces: the outlines our loaders decode, compared with a golden
   written by FreeType itself (tools/font/ft_parity_golden.py, FT_LOAD_NO_HINTING). The faces are built here byte by byte, so the repository holds no foreign
   font, and cover what no vendored face has. A section per face and size; a record names its glyph
   by index and lists the advance, the contour ends and the points (26.6, on the curve 1, conic 0,
   cubic 2).
   Arguments: where the faces are written, one path for each in the order of golden_faces; or
   refused and one path: the glyphs FreeType refuses too, and those we alone do (random, a matrix
   that enlarges past every glyph), each with the line that says why; or broken and one path: the
   TrueType glyphs our loader refuses, by their counts, and a face with a negative ascender. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "./../../support/test_bytes.hats"
staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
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
staload "data_font/resources/font_document_metrics.sats"
#include "font/raster/synthetic_sfnt.hats"
#include "font/raster/outline_print.hats"
#include "font/raster/synthetic_cff.hats"
#include "font/raster/synthetic_cff_faces.hats"

(* ---- the TrueType faces: placed components, and glyphs that are refused ---- *)
datatype TtfGlyphs =
    | TtfPlaced
    | TtfBroken

fun ttf_glyphs(set: TtfGlyphs): [n:nat] int(n) =
    case+ set of
    | TtfPlaced() => 7
    | TtfBroken() => 13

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

(* The header of a simple glyph of n contours whose box is empty. *)
fun simple_head(b: &Buf >> _, contours: int): void = let
    val () = put16(b, contours)
in
    put_box(b, 0, 0, 0, 0)
end

(* A flag byte (on the curve, both coordinates as before, repeated) for each run of 256 points of
   3000: 11 of them and one of 184. *)
fun same_points{r:nat} .<r>. (left: int(r), b: &Buf >> _): void =
    if left = 0 then
        put16(b, 57 * 256 + 183)
    else let
        val () = put16(b, 57 * 256 + 255)
    in
        same_points(left - 1, b)
    end

(* A component of gid at (0, 0), its arguments words. *)
fun plain_part(b: &Buf >> _, flags: int, gid: int): void = let
    val () = put16(b, flags + PLACED)
    val () = put16(b, gid)
in
    put32(b, 0)
end

(* gid 1 is whole; 2 is shorter than a header; 3 has more contours than the table; 4 ends inside its
   end points, 5 before its instruction length, 6 inside its instructions; 7 has more points than a
   glyph may; 8 has flags and no coordinates; 9 is 3000 points, 10 two of it; 11 ends inside its
   component; 12 is a component of itself. Their bytes end on a multiple of four, where loca starts. *)
fun broken_glyph(k: int, b: &Buf >> _): void =
    if k = 0 then
        ()
    else if k = 1 then
        plain_glyph(b)
    else if k = 2 then
        put_zeros(6, b)
    else if k = 3 then
        simple_head(b, 600)
    else if k = 4 then let
        val () = simple_head(b, 5)
    in
        put32(b, 0)
    end else if k <= 9 then let
        val () = simple_head(b, 1)
        val () = put16(b, if k = 7 then 5000 else if k = 9 then 2999 else 3)
    in
        if k = 5 then
            ()
        else if k = 6 then
            put16(b, 100)
        else let
            val () = put16(b, 0)
        in
            if k = 8 then
                put32(b, 16843009)
            else if k = 9 then
                same_points(11, b)
            else
                ()
        end
    end else let
        val () = compound_head(b)
    in
        if k = 10 then let
            val () = plain_part(b, MORE_COMPONENTS, 9)
        in
            plain_part(b, 0, 9)
        end else if k = 11 then
            put16(b, PLACED)
        else
            plain_part(b, 0, 12)
    end

fun ttf_glyph(set: TtfGlyphs, k: int, b: &Buf >> _): void =
    case+ set of
    | TtfPlaced() => compound_glyph(k, b)
    | TtfBroken() => broken_glyph(k, b)

fun compound_length(set: TtfGlyphs, k: int): int = let
    var t: Buf = buf_make(64)
    val () = ttf_glyph(set, k, t)
    val len = buf_len(t)
    val () = buf_free(t)
in
    len
end

fun compound_glyf{r:nat} .<r>. (set: TtfGlyphs, left: int(r), k: int, b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = ttf_glyph(set, k, b)
    in
        compound_glyf(set, left - 1, k + 1, b)
    end

(* The short loca: half of each glyph's start, and half of the end. *)
fun compound_loca{r:nat} .<r>. (
    set: TtfGlyphs,
    left: int(r),
    k: int,
    at: int,
    b: &Buf >> _
): void = let
    val () = put16(b, at / 2)
in
    if left = 0 then
        ()
    else
        compound_loca(set, left - 1, k + 1, at + compound_length(set, k), b)
end

(* maxp 1.0: the points and contours of a glyph and of a compound, one zone, two components of
   one level. *)
fun compound_maxp(b: &Buf >> _, glyphs: int): void = let
    val () = put32(b, WORD16_MODULUS)
    val () = put16(b, glyphs)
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

fun compound_face(set: TtfGlyphs): Buf = let
    val glyphs = ttf_glyphs(set)
    var glyf: Buf = buf_make(256)
    val () = compound_glyf(set, glyphs, 0, glyf)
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
    val () = table_record(b, 1819239265, loca_at, 2 * glyphs + 2) (* loca *)
    val () = table_record(b, 1835104368, COMPOUND_MAXP_AT, 32) (* maxp *)
    val () = sfnt_cmap(b)
    val () = sfnt_metrics_tables(b)
    val () = compound_maxp(b, glyphs)
    val () = append_owned(b, glyf)
    val () = compound_loca(set, glyphs, 0, 0, b)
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
    print_fixture(argument_at(1), "compound", compound_face(TtfPlaced()))
        + print_fixture(
            argument_at(2),
            "cff",
            parity_named(MatrixNone(), ParityGlyphs(), PARITY_GLYPHS)
        )
        + print_fixture(
            argument_at(3),
            "cff_slanted",
            parity_named(MatrixSlanted(), ParityGlyphs(), PARITY_GLYPHS)
        )
        + print_fixture(
            argument_at(4),
            "cff_turned",
            parity_named(MatrixTurned(), ParityGlyphs(), PARITY_GLYPHS)
        )
        + print_fixture(
            argument_at(5),
            "cff_coarse",
            parity_named(MatrixCoarse(), ParityGlyphs(), PARITY_GLYPHS)
        )
        + print_fixture(argument_at(6), "cid_joined", parity_keyed(MatrixUsual(), FontDicts()))
        + print_fixture(argument_at(7), "cid_slanted", parity_keyed(MatrixSlanted(), FontDicts()))
        + print_fixture(argument_at(8), "cid_alone", parity_keyed(MatrixNone(), FontDictsAlone()))

fun refused_faces(path: string): int =
    print_fixture(path, "refused", parity_named(MatrixNone(), RefusedGlyphs(), REFUSED_GLYPHS))
        + print_fixture(path, "unusable", parity_named(MatrixUnusable(), ParityGlyphs(), 2))

(* ---- the refused TrueType glyphs: their counts, after the line that says why ---- *)
fun print_counts{r,g:nat} .<r>. (left: int(r), f: !Font, gid: int(g)): void =
    if left = 0 then
        ()
    else let
        val _ = load_outline(f, gid)
        val () = font_work_publish(f)
        val () = println!(
            "gid=",
            gid,
            " contours=",
            font_get_contour_count(f),
            " points=",
            font_get_point_count(f)
        )
    in
        print_counts(left - 1, f, gid + 1)
    end

(* The two bytes at at made the word -200, inside b. *)
fun word_negated{n:nat}(b: !BufN(n), at: Nat): bool =
    if bufn_capacity(b) - 2 >= at then let
        val () = bufn_set(b, at, 255)
        val () = bufn_set(b, at + 1, 56)
    in
        true
    end else
        false

(* The hhea ascender of a face of compound_face made -200. *)
fun ascender_negated(b: !Buf): bool = let
    val () = buf_index_borrow(b)
    val done = word_negated(b, COMPOUND_TABLES_AT + SFNT_HHEA_IN + 4)
    val () = buf_unindex_borrow(b)
in
    done
end

fun broken_face(path: string): int = let
    val image = compound_face(TtfBroken())
    val negated = ascender_negated(image)
    val wrote = fs_write_buf(path, image, buf_len(image))
    val () = buf_free(image)
    val f = font_open()
    val loaded = font_use_file(f, path)
    val () = println!("section broken")
    val () = print_counts(ttf_glyphs(TtfBroken()), f, 0)
    val metrics = font_document_metrics(f)
    val () = font_work_publish(f)
    val () = println!("document_ascent=", metrics.ascent)
    val () = font_free(f)
in
    if not(negated) then
        1
    else if wrote <> 1 then
        1
    else if loaded then
        0
    else
        1
end

(* The one-path modes: refused or broken. *)
fun one_face(mode: string, path: string): int =
    if mode = "broken" then
        broken_face(path)
    else
        refused_faces(path)

implement main0() =
    if ieq(argument_count(), 9) then
        (if igt(golden_faces(), 0) then exit(1) else ())
    else if ieq(argument_count(), 3) then (
        if igt(one_face(argument_at(1), argument_at(2)), 0) then
            exit(1)
        else
            ()
    ) else
        exit(2)
