#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "os/fs_buf.sats"
staload "os/cstr.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
#include "support/test_font_files.hats"
staload "support/test_os_airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_geometry.sats"
staload "data_font/private/font_scan.sats"
staload "data_font/private/font_metrics.sats"
staload "data_font/private/font_math.sats"
staload "data_font/raster/private/font_outline_cff.sats"

(* Type 2 subroutine calls (callsubr / callgsubr) over synthetic CFF faces built byte by byte:
   the first and last subroutine of each bias (107 below 1240 subroutines, 1131 from 1240), a
   biased index below 0 and one past the count, global -> local -> global nesting, the 16-deep
   call limit, endchar inside a subroutine and, in CID faces, the local subroutines chosen by
   FDSelect (format 0 and 3). Every glyph's decoded points and contour ends are printed and
   compared with a golden file (compare_cff_subr.cmake). The same printer dumps a real face
   (dump <file>) and a timing loop rasterizes every glyph of one (bench <file> ...). *)

#define NAMED_GLYPHS 7
#define NAMED_LOCALS 4
#define CID_GLYPHS 4
#define CID_GSUBRS 2
#define CID_LOCALS0 1
#define CID_LOCALS1 2
(* Header (4), Name INDEX (6), Top DICT INDEX (5 + its dictionary), String INDEX (2). *)
#define NAMED_TOP_DICT_BYTES 17
#define NAMED_PREFIX_BYTES 34
#define CID_TOP_DICT_BYTES 20
#define CID_PREFIX_BYTES 37
(* A private dictionary holding only Subrs (an int32 operand and op 19). *)
#define PRIVATE_DICT_BYTES 6
(* Two font dictionaries of 11 bytes each behind a one-byte-offset INDEX header. *)
#define FDARRAY_BYTES 28
(* The SFNT wrapper: directory, then cmap, head, hhea, hmtx, maxp; the CFF table last. *)
#define SFNT_CMAP_AT 108
#define SFNT_HEAD_AT 156
#define SFNT_HHEA_AT 212
#define SFNT_HMTX_AT 248
#define SFNT_MAXP_AT 264
#define SFNT_CFF_AT 272

(* The subroutine bias of the Type 2 specification, written here independently of the engine. *)
fun subr_bias(count: int): int =
    if count < 1240 then
        107
    else if count < 33900 then
        1131
    else
        32768

fun put8(b: &Buf >> _, v: int): void = buf_push(b, v)

fun put16(b: &Buf >> _, v: int): void = let
    val u: int = if v < 0 then v + 65536 else v
    val () = buf_push(b, g0int_div(u, 256))
in
    buf_push(b, g0int_mod(u, 256))
end

fun put32(b: &Buf >> _, v: int): void = let
    val () = put16(b, v / 65536)
in
    put16(b, v % 65536)
end

fun put_zeros{r:nat} .<r>. (left: int(r), b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = put8(b, 0)
    in
        put_zeros(left - 1, b)
    end

fun append_owned(dst: &Buf >> _, src: Buf): void = let
    val () = buf_index_borrow(src)
    val () = buf_append_whole(dst, src)
    val () = buf_unindex_borrow(src)
in
    buf_free(src)
end

(* ---- Type 2 charstring words ---- *)
fun cs_num(b: &Buf >> _, v: int): void = let
    val () = put8(b, 28)
in
    put16(b, v)
end

fun cs_line(b: &Buf >> _, dx: int, dy: int): void = let
    val () = cs_num(b, dx)
    val () = cs_num(b, dy)
in
    put8(b, 5)
end

fun cs_move(b: &Buf >> _, dx: int, dy: int): void = let
    val () = cs_num(b, dx)
    val () = cs_num(b, dy)
in
    put8(b, 21)
end

fun cs_callsubr(b: &Buf >> _, operand: int): void = let
    val () = cs_num(b, operand)
in
    put8(b, 10)
end

fun cs_callgsubr(b: &Buf >> _, operand: int): void = let
    val () = cs_num(b, operand)
in
    put8(b, 29)
end

fun cs_return(b: &Buf >> _): void = put8(b, 11)

fun cs_endchar(b: &Buf >> _): void = put8(b, 14)

fun dict_int(b: &Buf >> _, v: int): void = let
    val () = put8(b, 29)
in
    put32(b, v)
end

(* ---- the subroutines and glyphs of the faces ---- *)

(* Global subroutines of the name-keyed face (n of them): the first, the second (which calls
   local 0), the one before last (ending the glyph) and the last draw; the rest only return. *)
fun named_gsubr(n: int, k: int, b: &Buf >> _): void =
    if k = 0 then let
        val () = cs_line(b, 100, 0)
    in
        cs_return(b)
    end else if k = 1 then let
        val () = cs_line(b, 0, 200)
        val () = cs_callsubr(b, ~107)
    in
        cs_return(b)
    end else if k = n - 2 then let
        val () = cs_line(b, ~50, ~50)
    in
        cs_endchar(b)
    end else if k = n - 1 then let
        val () = cs_line(b, 300, 300)
    in
        cs_return(b)
    end else
        cs_return(b)

(* Local subroutines of the name-keyed face: 0 draws, 1 calls global 1 (which calls local 0),
   2 calls local 0, 3 draws and calls itself until the call stack is full. *)
fun named_local(n: int, k: int, b: &Buf >> _): void =
    if k = 0 then let
        val () = cs_line(b, 7, 0)
    in
        cs_return(b)
    end else if k = 1 then let
        val () = cs_callgsubr(b, 1 - subr_bias(n))
        val () = cs_line(b, 0, 9)
    in
        cs_return(b)
    end else if k = 2 then let
        val () = cs_callsubr(b, ~107)
    in
        cs_return(b)
    end else let
        val () = cs_line(b, 1, 1)
        val () = cs_callsubr(b, ~104)
    in
        cs_return(b)
    end

(* gid 1: the first and last global subroutine; gid 2: local calls and nesting. *)
fun named_glyph_calls(n: int, k: int, b: &Buf >> _): void = let
    val gb = subr_bias(n)
    val () = cs_move(b, 10, 20)
    val () =
        if k = 1 then let
            val () = cs_callgsubr(b, 0 - gb)
        in
            cs_callgsubr(b, n - 1 - gb)
        end else let
            val () = cs_callsubr(b, ~107)
            val () = cs_callsubr(b, ~106)
        in
            cs_callsubr(b, ~105)
        end
in
    cs_endchar(b)
end

(* gid 3: biased indices below 0 and at or past the count name no subroutine. *)
fun named_glyph_missing(n: int, b: &Buf >> _): void = let
    val gb = subr_bias(n)
    val () = cs_move(b, 10, 20)
    val () = cs_line(b, 5, 5)
    val () = cs_callgsubr(b, ~1 - gb)
    val () = cs_line(b, 6, 6)
    val () = cs_callgsubr(b, n - gb)
    val () = cs_line(b, 7, 7)
    val () = cs_callsubr(b, ~108)
    val () = cs_callsubr(b, ~103)
    val () = cs_callgsubr(b, 32767)
    val () = cs_line(b, 8, 8)
in
    cs_endchar(b)
end

(* gid 4: the self-calling local subroutine; gid 5: endchar inside a global subroutine;
   gid 6: one- and two-byte operand forms (-107 calls local 0, -108 names none). *)
fun named_glyph_frames(n: int, k: int, b: &Buf >> _): void =
    if k = 4 then let
        val () = cs_move(b, 0, 0)
        val () = cs_callsubr(b, ~104)
    in
        cs_endchar(b)
    end else if k = 5 then let
        val () = cs_move(b, 10, 20)
        val () = cs_line(b, 1, 0)
        val () = cs_callgsubr(b, n - 2 - subr_bias(n))
        val () = cs_line(b, 99, 99)
    in
        cs_endchar(b)
    end else let
        val () = cs_move(b, 10, 20)
        val () = put8(b, 32)
        val () = put8(b, 10)
        val () = put8(b, 251)
        val () = put8(b, 0)
        val () = put8(b, 10)
        val () = cs_line(b, 2, 2)
    in
        cs_endchar(b)
    end

fun named_glyph(n: int, k: int, b: &Buf >> _): void =
    if k = 0 then
        cs_endchar(b)
    else if k <= 2 then
        named_glyph_calls(n, k, b)
    else if k = 3 then
        named_glyph_missing(n, b)
    else
        named_glyph_frames(n, k, b)

(* The global subroutines of the CID face: 0 draws and calls local 0 of the glyph's font dict. *)
fun cid_gsubr(k: int, b: &Buf >> _): void =
    if k = 0 then let
        val () = cs_line(b, 0, 11)
        val () = cs_callsubr(b, ~107)
    in
        cs_return(b)
    end else
        cs_return(b)

fun cid_local0(b: &Buf >> _): void = let
    val () = cs_line(b, 3, 0)
in
    cs_return(b)
end

fun cid_local1(k: int, b: &Buf >> _): void =
    if k = 0 then let
        val () = cs_line(b, 0, 4)
    in
        cs_return(b)
    end else let
        val () = cs_line(b, 5, 5)
    in
        cs_return(b)
    end

(* gid 1 (font dict 0, one local) and gid 2 (font dict 1, two locals) run the same program;
   gid 3 (font dict 1) names a local past its count. *)
fun cid_glyph(k: int, b: &Buf >> _): void =
    if k = 0 then
        cs_endchar(b)
    else if k <= 2 then let
        val () = cs_move(b, 10, 20)
        val () = cs_callsubr(b, ~107)
        val () = cs_callsubr(b, ~106)
        val () = cs_callgsubr(b, ~107)
    in
        cs_endchar(b)
    end else let
        val () = cs_move(b, 1, 1)
        val () = cs_line(b, 2, 0)
        val () = cs_callsubr(b, ~105)
        val () = cs_line(b, 0, 2)
    in
        cs_endchar(b)
    end

datatype CffItems =
    | NamedGsubrs
    | NamedLocals
    | NamedGlyphs
    | CidGsubrs
    | CidLocals0
    | CidLocals1
    | CidGlyphs

fun item_bytes(kind: CffItems, n: int, k: int, b: &Buf >> _): void =
    case+ kind of
    | NamedGsubrs() => named_gsubr(n, k, b)
    | NamedLocals() => named_local(n, k, b)
    | NamedGlyphs() => named_glyph(n, k, b)
    | CidGsubrs() => cid_gsubr(k, b)
    | CidLocals0() => cid_local0(b)
    | CidLocals1() => cid_local1(k, b)
    | CidGlyphs() => cid_glyph(k, b)

fun item_length(kind: CffItems, n: int, k: int): int = let
    var t: Buf = buf_make(16)
    val () = item_bytes(kind, n, k, t)
    val len = buf_len(t)
    val () = buf_free(t)
in
    len
end

(* ---- INDEX, DICT and table assembly ---- *)
fun index_offsets{r:nat} .<r>. (
    left: int(r),
    kind: CffItems,
    n: int,
    k: int,
    off: int,
    b: &Buf >> _
): void =
    if left = 0 then
        ()
    else let
        val () = put32(b, off)
    in
        if left = 1 then
            ()
        else
            index_offsets(left - 1, kind, n, k + 1, off + item_length(kind, n, k), b)
    end

fun index_items{r:nat} .<r>. (left: int(r), kind: CffItems, n: int, k: int, b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = item_bytes(kind, n, k, b)
    in
        index_items(left - 1, kind, n, k + 1, b)
    end

(* An INDEX of count items with four-byte offsets. *)
fun index_buf{c:nat}(kind: CffItems, count: int(c), n: int): Buf = let
    var b: Buf = buf_make(64)
    val () = put16(b, count)
    val () =
        if count = 0 then
            ()
        else let
            val () = put8(b, 4)
            val () = index_offsets(count + 1, kind, n, 0, 1, b)
        in
            index_items(count, kind, n, 0, b)
        end
in
    b
end

fun cff_head_and_name(b: &Buf >> _): void = let
    val () = put8(b, 1)
    val () = put8(b, 0)
    val () = put8(b, 4)
    val () = put8(b, 4)
    val () = put16(b, 1)
    val () = put8(b, 1)
    val () = put8(b, 1)
    val () = put8(b, 2)
in
    put8(b, 65)
end

fun top_index_head(b: &Buf >> _, dict_bytes: int): void = let
    val () = put16(b, 1)
    val () = put8(b, 1)
    val () = put8(b, 1)
in
    put8(b, 1 + dict_bytes)
end

fun private_subrs(b: &Buf >> _): void = let
    val () = dict_int(b, PRIVATE_DICT_BYTES)
in
    put8(b, 19)
end

(* A name-keyed face of n global subroutines and NAMED_LOCALS local ones. *)
fun cff_named{g:nat}(gsubrs: int(g)): Buf = let
    val gs = index_buf(NamedGsubrs(), gsubrs, gsubrs)
    val cs = index_buf(NamedGlyphs(), NAMED_GLYPHS, gsubrs)
    val ls = index_buf(NamedLocals(), NAMED_LOCALS, gsubrs)
    val cs_off = NAMED_PREFIX_BYTES + buf_len(gs)
    val priv_off = cs_off + buf_len(cs)
    var c: Buf = buf_make(256)
    val () = cff_head_and_name(c)
    val () = top_index_head(c, NAMED_TOP_DICT_BYTES)
    val () = dict_int(c, cs_off)
    val () = put8(c, 17)
    val () = dict_int(c, PRIVATE_DICT_BYTES)
    val () = dict_int(c, priv_off)
    val () = put8(c, 18)
    val () = put16(c, 0)
    val () = append_owned(c, gs)
    val () = append_owned(c, cs)
    val () = private_subrs(c)
    val () = append_owned(c, ls)
in
    c
end

datatype FdSelectFormat =
    | FdSelect0
    | FdSelect3

(* gid 0 and 1 use font dict 0, gid 2 and 3 font dict 1. *)
fun fdselect_bytes(fmt: FdSelectFormat): Buf = let
    var b: Buf = buf_make(16)
    val () = (
        case+ fmt of
        | FdSelect0() => let
                val () = put8(b, 0)
                val () = put8(b, 0)
                val () = put8(b, 0)
                val () = put8(b, 1)
            in
                put8(b, 1)
            end
        | FdSelect3() => let
                val () = put8(b, 3)
                val () = put16(b, 2)
                val () = put16(b, 0)
                val () = put8(b, 0)
                val () = put16(b, 2)
                val () = put8(b, 1)
            in
                put16(b, CID_GLYPHS)
            end
    ): void
in
    b
end

fun fdarray_bytes(b: &Buf >> _, priv0: int, priv1: int): void = let
    val () = put16(b, 2)
    val () = put8(b, 1)
    val () = put8(b, 1)
    val () = put8(b, 12)
    val () = put8(b, 23)
    val () = dict_int(b, PRIVATE_DICT_BYTES)
    val () = dict_int(b, priv0)
    val () = put8(b, 18)
    val () = dict_int(b, PRIVATE_DICT_BYTES)
    val () = dict_int(b, priv1)
in
    put8(b, 18)
end

(* A CID-keyed face: two font dicts with their own local subroutines, chosen by FDSelect. *)
fun cff_cid(fmt: FdSelectFormat): Buf = let
    val gs = index_buf(CidGsubrs(), CID_GSUBRS, CID_GSUBRS)
    val cs = index_buf(CidGlyphs(), CID_GLYPHS, CID_GSUBRS)
    val l0 = index_buf(CidLocals0(), CID_LOCALS0, CID_GSUBRS)
    val l1 = index_buf(CidLocals1(), CID_LOCALS1, CID_GSUBRS)
    val fds = fdselect_bytes(fmt)
    val cs_off = CID_PREFIX_BYTES + buf_len(gs)
    val fds_off = cs_off + buf_len(cs)
    val fda_off = fds_off + buf_len(fds)
    val priv0 = fda_off + FDARRAY_BYTES
    val priv1 = priv0 + PRIVATE_DICT_BYTES + buf_len(l0)
    var c: Buf = buf_make(256)
    val () = cff_head_and_name(c)
    val () = top_index_head(c, CID_TOP_DICT_BYTES)
    val () = dict_int(c, cs_off)
    val () = put8(c, 17)
    val () = dict_int(c, fda_off)
    val () = put8(c, 12)
    val () = put8(c, 36)
    val () = dict_int(c, fds_off)
    val () = put8(c, 12)
    val () = put8(c, 37)
    val () = put16(c, 0)
    val () = append_owned(c, gs)
    val () = append_owned(c, cs)
    val () = append_owned(c, fds)
    val () = fdarray_bytes(c, priv0, priv1)
    val () = private_subrs(c)
    val () = append_owned(c, l0)
    val () = private_subrs(c)
    val () = append_owned(c, l1)
in
    c
end

fun table_record(b: &Buf >> _, tag: int, at: int, bytes: int): void = let
    val () = put32(b, tag)
    val () = put32(b, 0)
    val () = put32(b, at)
in
    put32(b, bytes)
end

(* cmap format 4 mapping 'A' to glyph 1 (48 bytes). *)
fun sfnt_cmap(b: &Buf >> _): void = let
    val () = put16(b, 0)
    val () = put16(b, 1)
    val () = put16(b, 3)
    val () = put16(b, 1)
    val () = put32(b, 12)
    val () = put16(b, 4)
    val () = put16(b, 32)
    val () = put16(b, 0)
    val () = put16(b, 4)
    val () = put_zeros(6, b)
    val () = put16(b, 65)
    val () = put16(b, 65535)
    val () = put16(b, 0)
    val () = put16(b, 65)
    val () = put16(b, 65535)
    val () = put16(b, 65472)
    val () = put16(b, 1)
in
    put_zeros(8, b)
end

(* head (54 bytes, padded to 56), hhea (36), hmtx (one long metric, 16), maxp 0.5 (6, padded to 8). *)
fun sfnt_metrics_tables(b: &Buf >> _, glyphs: int): void = let
    val () = put_zeros(12, b)
    val () = put32(b, 1594834165)
    val () = put16(b, 0)
    val () = put16(b, 1000)
    val () = put_zeros(36, b)
    val () = put32(b, WORD16_MODULUS)
    val () = put16(b, 800)
    val () = put16(b, ~200)
    val () = put_zeros(24, b)
    val () = put16(b, 0)
    val () = put16(b, 1)
    val () = put16(b, 500)
    val () = put_zeros(14, b)
    val () = put32(b, 20480)
    val () = put16(b, glyphs)
in
    put16(b, 0)
end

fun sfnt_wrap(glyphs: int, cff: Buf): Buf = let
    var b: Buf = buf_make(512)
    val () = put32(b, 1330926671) (* OTTO *)
    val () = put16(b, 6)
    val () = put16(b, 64)
    val () = put16(b, 2)
    val () = put16(b, 32)
    val () = table_record(b, 1128678944, SFNT_CFF_AT, buf_len(cff)) (* CFF  *)
    val () = table_record(b, 1668112752, SFNT_CMAP_AT, 48) (* cmap *)
    val () = table_record(b, 1751474532, SFNT_HEAD_AT, 54) (* head *)
    val () = table_record(b, 1751672161, SFNT_HHEA_AT, 36) (* hhea *)
    val () = table_record(b, 1752003704, SFNT_HMTX_AT, 16) (* hmtx *)
    val () = table_record(b, 1835104368, SFNT_MAXP_AT, 6) (* maxp *)
    val () = sfnt_cmap(b)
    val () = sfnt_metrics_tables(b, glyphs)
    val () = append_owned(b, cff)
in
    b
end

(* ---- outline printing ---- *)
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

fun print_glyph{g:nat}(f: !Font, name: string, gid: int(g)): void = let
    val () = load_cff_outline(f, gid)
    val np = font_get_point_count(f)
    val nc = font_get_contour_count(f)
    val () = print!("font=", name, " gid=", gid, " points=", np, " contours=", nc, " ends")
    val () = print_ends(nc, f, 0)
    val () = print!(" pts")
    val () = print_points(np, f, 0)
in
    print_newline()
end

fun print_glyphs{r,g:nat} .<r>. (left: int(r), f: !Font, name: string, gid: int(g)): void =
    if left = 0 then
        ()
    else let
        val () = print_glyph(f, name, gid)
    in
        print_glyphs(left - 1, f, name, gid + 1)
    end

(* Every glyph of the face at path: 0 when it loads as a CFF face, 1 otherwise. *)
fun print_face(path: string, name: string): int = let
    val f = font_open()
    val loaded = font_use_file(f, path)
    val is_cff = font_outline_is_cff(f)
    val n = airlock_int(font_get_glyph_count(f))
    val errors: int =
        if n < 0 then
            1
        else if not(loaded) then
            1
        else if not(is_cff) then
            1
        else let
            val () = print_glyphs(n, f, name, 0)
        in
            0
        end
    val () = font_free(f)
    val () =
        if igt(errors, 0) then
            println!("event=cff_subr_face font=", name, " status=rejected")
        else
            ()
in
    errors
end

fun print_fixture(path: string, name: string, image: Buf): int = let
    val wrote = fs_write_buf(path, image, buf_len(image))
    val () = buf_free(image)
in
    if wrote = 1 then print_face(path, name) else 1
end

fun fixture_cases(path: string): int = let
    val a = print_fixture(path, "named1239", sfnt_wrap(NAMED_GLYPHS, cff_named(1239)))
    val b = print_fixture(path, "named1240", sfnt_wrap(NAMED_GLYPHS, cff_named(1240)))
    val c = print_fixture(path, "cid_fds3", sfnt_wrap(CID_GLYPHS, cff_cid(FdSelect3())))
    val d = print_fixture(path, "cid_fds0", sfnt_wrap(CID_GLYPHS, cff_cid(FdSelect0())))
in
    a + b + c + d
end

(* ---- timing: every glyph of a face decoded (outline) or decoded and scanned (raster) ---- *)
fun raster_points(f: !Font, npts: PointCount): void =
    if npts <= 0 then
        ()
    else let
        var minx: int = pt_x(f, 0)
        var miny: int = pt_y(f, 0)
        var maxx: int = minx
        var maxy: int = miny
        val () = bbox(f, npts, minx, miny, maxx, maxy)
        val sc1 = scale_of(f)
        val bw = glyph_box_side(n_i2d(maxx - minx) * sc1)
        val bh = glyph_box_side(n_i2d(maxy - miny) * sc1)
        val () = cff_contours(f, font_get_contour_count(f), n_i2d(minx), n_i2d(maxy), sc1 * 16.0)
    in
        raster_scan_to_atlas(f, 0, 0, bw, bh)
    end

fun bench_glyphs{r,g:nat} .<r>. (left: int(r), f: !Font, scan: bool, gid: int(g), acc: int): int =
    if left = 0 then
        acc
    else let
        val () = load_cff_outline(f, gid)
        val npts = font_get_point_count(f)
        val () = if scan then raster_points(f, npts) else ()
    in
        bench_glyphs(left - 1, f, scan, gid + 1, (acc + npts + 1) % 1000003)
    end

fun bench_reps{r,n:nat} .<r>. (left: int(r), f: !Font, scan: bool, n: int(n), acc: int): int =
    if left = 0 then
        acc
    else
        bench_reps(left - 1, f, scan, n, bench_glyphs(n, f, scan, 0, acc))

fun bench_rounds{r,n,k:nat} .<r>. (
    pf: !Ingress | left: int(r),
    f: !Font,
    scan: bool,
    n: int(n),
    reps: int(k),
    round: int
): void =
    if left = 0 then
        ()
    else let
        val t0 = ingress_now(pf | )
        val acc = bench_reps(reps, f, scan, n, 0)
        val t1 = ingress_now(pf | )
        val () = println!("event=cff_bench round=", round, " ns=", t1 - t0, " check=", acc)
    in
        bench_rounds(pf | left - 1, f, scan, n, reps, round + 1)
    end

fun bench_face(path: string, scan: bool, rounds: int, reps: int): int = let
    val f = font_open()
    val loaded = font_use_file(f, path)
    val () = font_set_px(f, 32)
    val n = airlock_int(font_get_glyph_count(f))
    val r = airlock_int(rounds)
    val k = airlock_int(reps)
    val errors: int =
        if n < 0 then
            1
        else if r < 0 then
            1
        else if k < 0 then
            1
        else if not(loaded) then
            1
        else if not(font_outline_is_cff(f)) then
            1
        else let
            val (pf | ()) = ingress_open()
            val () = bench_rounds(pf | r, f, scan, n, k, 0)
            prval () = ingress_close(pf)
        in
            0
        end
    val () = font_free(f)
in
    errors
end

fun mode_is(i: int, name: string): bool = ieq(c_strcmp(c_argv(i), name), 0)

fun run_mode(): int =
    if ieq(c_argc(), 2) then let
        val errors = fixture_cases(c_argv(1))
        val () = println!("event=cff_subr_contracts errors=", errors)
    in
        errors
    end else if ieq(c_argc(), 3) andalso mode_is(1, "dump") then
        print_face(c_argv(2), "face")
    else if ieq(c_argc(), 6) andalso mode_is(1, "bench") then
        bench_face(c_argv(2), mode_is(3, "raster"), c_atoi(c_argv(4)), c_atoi(c_argv(5)))
    else
        2

implement main0() = if igt(run_mode(), 0) then exit(1) else ()
