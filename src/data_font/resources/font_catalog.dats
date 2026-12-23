#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef LIST_EMBEDDED_PATH_INITIAL_BYTES = 1024
macdef META_RECORD_BYTES = 16
macdef META_RECORD_WORDS = 4

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_embedded.sats"
staload "foundation/work_tally.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

(* Embedded face listing and default selection. *)
staload "data_font/resources/private/font_catalog.sats"

(* The byte length of an embedded table string, compared with SZ_MAX as a size first (the table's
   strings are short constants); a longer one, which the table never holds, lists as empty. *)
fn embedded_length{n:nat}(s: string(n)):<> Sz = let
    val len = string1_length(s)
in
    if len <= i2sz(SZ_MAX_VALUE) then sz2i(len) else 0
end

fn buf_append_str{n:nat}(b: &Buf >> _, s: string(n)):<1> void =
    buf_append(b, c_str_ptr(s), embedded_length(s))

(* Record i occupies words 4i .. 4i+3 of meta: 16*i+16 <= c proves all four offsets. *)
fn meta_words{c,i:nat | 16 * i + 16 <= c; c <= SZ_MAX}(
    meta: !BufN(c),
    i: int(i),
    poff: Nat,
    plen: Nat,
    noff: Nat,
    nlen: Nat
):<!wrt> void = let
    val () = bufn_set32(meta, 4 * i, poff)
    val () = bufn_set32(meta, 4 * i + 1, plen)
    val () = bufn_set32(meta, 4 * i + 2, noff)
in
    bufn_set32(meta, 4 * i + 3, nlen)
end

(* Record i of meta: path offset, path bytes, name offset, name bytes. The table grows to hold
   16 bytes for each of the i + 1 records first; bufn_reserve states the capacity it reached. *)
fn meta_put{i,c:nat | i < EMBEDDED_FONTS_MAX}(
    meta: &BufN(c) >> BufN(m),
    i: int(i),
    poff: Nat,
    plen: Nat,
    noff: Nat,
    nlen: Nat
):<1> #[m:nat | c <= m; 16 * i + 16 <= m; m <= SZ_MAX] void = let
    val () = bufn_reserve(meta, (i + 1) * META_RECORD_BYTES)
in
    meta_words(meta, i, poff, plen, noff, nlen)
end

fn list_one{i,c:nat | i < EMBEDDED_FONTS_MAX}(
    index: int(i),
    paths: &Buf >> _,
    names: &Buf >> _,
    meta: &BufN(c) >> BufN(m)
):<1> #[m:nat | c <= m; 16 * i + 16 <= m; m <= SZ_MAX] void = let
    val face_ref = embedded_font_ref(index)
    val name = embedded_font_name(index)
    val poff = buf_len(paths)
    val noff = buf_len(names)
    val () = buf_append_str(paths, face_ref)
    val () = buf_append_str(names, name)
in
    meta_put(meta, index, poff, embedded_length(face_ref), noff, embedded_length(name))
end

(* The records of the n faces from index on: meta holds 16 bytes for each record before index,
   and for each after it on return. *)
fun list_from{n,i,c:nat | i + n <= EMBEDDED_FONTS_MAX; 16 * i <= c; c <= SZ_MAX} .<n>. (
    rem: int(n),
    index: int(i),
    paths: &Buf >> _,
    names: &Buf >> _,
    meta: &BufN(c) >> BufN(m)
):<1> #[m:nat | 16 * (i + n) <= m; m <= SZ_MAX] void =
    if rem = 0 then
        ()
    else let
        val () = list_one(index, paths, names, meta)
    in
        list_from(rem - 1, index + 1, paths, names, meta)
    end

implement font_list_embedded(paths, names, meta) = let
    val () = buf_clear(paths)
    val () = buf_clear(names)
    val () = buf_clear(meta)
    val @{faces = total, table = _} = embedded_font_count()
    val () = buf_index_var(meta)
    val () = list_from(total, 0, paths, names, meta)
in
    total
end

(* The number of embedded faces; a refused table is reported on f and has none. *)
fn embedded_faces(f: !Font):<!wrt> [n:nat | n <= EMBEDDED_FONTS_MAX] int(n) = let
    val total = embedded_font_count()
    val () =
        case+ total.table of
        | EmbeddedTableRead() => ()
        | EmbeddedTableRefused() => font_report(f, ReportFont(ReportEmbeddedCount()))
in
    total.faces
end

(* The first embedded face of index and after that loads, last when none does. *)
fun load_embedded_from{n,i:nat | i + n <= EMBEDDED_FONTS_MAX} .<n>. (
    rem: int(n),
    f: !Font,
    index: int(i),
    last: FaceUse
):<1> FaceUse =
    if rem = 0 then
        last
    else let
        val use = font_use_face(f, embedded_font_ref(index), None_vt())
    in
        if face_taken(use) then
            use
        else
            load_embedded_from(rem - 1, f, index + 1, use)
    end

(* The style faces of the default face, embedded beside it (cmake/EmbeddedFonts.cmake). *)
fn style_face_ref(face: StyleFace):<> string =
    case+ face of
    | StyleFaceStrong() => "embedded:IBMPlexMono-SemiBold"
    | StyleFaceItalic() => "embedded:IBMPlexMono-LightItalic"
    | StyleFaceLight() => "embedded:IBMPlexMono-Light"

(* A style face that does not load leaves its style to the regular face (font_has_style_face
   tells). *)
fn load_style(f: !Font, face: StyleFace):<1> void = let
    val use = font_use_style_face(f, face, style_face_ref(face), None_vt())
in
    ()
end

(* The build-time default face with its style faces first, then any other embedded face. *)
fn load_embedded_default(f: !Font):<1> FaceUse = let
    val use = font_use_face(f, embedded_font_default_ref(), None_vt())
in
    if face_taken(use) then let
        val () = load_style(f, StyleFaceStrong())
        val () = load_style(f, StyleFaceItalic())
        val () = load_style(f, StyleFaceLight())
    in
        use
    end else
        load_embedded_from(embedded_faces(f), f, 0, use)
end

(* The embedded faces; the environment's faces come first and fontconfig's system face last,
   both asked by the shell. *)
implement font_load_embedded_default(f) = load_embedded_default(f)

implement load_default(f) = let
    val use = load_embedded_default(f)
in
    face_taken(use)
end
