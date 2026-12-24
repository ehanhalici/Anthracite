#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "mem.sats"
staload "os/files.sats"
staload "os/cstr.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_header.sats"
staload "data_font/opentype/definition/gdef_classes.sats"
staload "font/opentype/definition/gdef_contracts.sats"

(* The definitions are bound to the image they were parsed from; a shorter one answers no class. *)
fun gdef_glyph_kind_in{n,m:nat}(
    b: !BufN(n),
    metadata: GdefClassMetadataOf(m),
    glyph: int
): GdefGlyphKind = let
    var m: GdefClassMetadataOf(m) = metadata
    val classes = m.classes
in
    if classes.image <= bufn_capacity(b) then
        gdef_glyph_kind_n(b, m, ot_fixture_glyph(glyph))
    else
        GlyphUnclassified()
end

fun gdef_glyph_kind_t(b: !Buf, metadata: GdefClassMetadata, glyph: int): GdefGlyphKind = let
    val () = buf_index_borrow(b)
    val r = gdef_glyph_kind_in(b, metadata, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun is_mark(k: GdefGlyphKind): bool =
    case+ k of
    | GlyphMark() => true
    | GlyphBase() => false
    | GlyphUnclassified() => false
    | GlyphLigature() => false
    | GlyphComponent() => false

fun class_code(k: GdefGlyphKind): int =
    case+ k of
    | GlyphUnclassified() => 0
    | GlyphBase() => 1
    | GlyphLigature() => 2
    | GlyphMark() => 3
    | GlyphComponent() => 4

fun glyphs(
    b: !Buf,
    info: SfntInfo,
    h: GdefHeaderInfo,
    base: Nat,
    mark: Nat,
    expected: GdefGlyphKind
): Nat =
    if info.glyphs < 1 then
        1
    else
        case+ gdef_classes_parse(b, h, info.glyphs) of
        | ~GdefClassRejected(e) => 1
        | ~GdefClassAccepted(m) => let
                val bg = sfnt_map(b, info, base)
                val mg = sfnt_map(b, info, mark)
                val bk = gdef_glyph_kind_t(b, m, bg)
                val mk = gdef_glyph_kind_t(b, m, mg)
                val base_ok = ieq(class_code(bk), class_code(expected))
                val mark_ok = is_mark(mk)
                val () = println!(
                    "event=gdef_font base_gid=",
                    bg,
                    " mark_gid=",
                    mg,
                    " base_class=",
                    class_code(bk),
                    " mark_class=",
                    class_code(mk),
                    " base_class_ok=",
                    base_ok,
                    " mark_class_ok=",
                    mark_ok
                )
            in
                if base_ok andalso mark_ok andalso igt(bg, 0) andalso igt(mg, 0) then
                    0
                else
                    1
            end

fun table(b: !Buf, info: SfntInfo, base: Nat, mark: Nat, expected: GdefGlyphKind): Nat =
    case+ sfnt_info_table(info, TableGdef()) of
    | ~NoSfntTable() => 1
    | ~HasSfntTable(span) =>
        case+ gdef_header_parse(b, span) of
        | ~GdefHeaderRejected(e) => 1
        | ~GdefHeaderAccepted(h) => glyphs(b, info, h, base, mark, expected)

fun face(face: !SfntFace, base: Nat, mark: Nat, expected: GdefGlyphKind): Nat = let
    val+ SfntFace(b, info, _) = face
in
    table(b, info, base, mark, expected)
end

implement gdef_test_font(path, base, mark, expected) =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(font) => let
            val errors: Nat = face(font, base, mark, expected)
            val () = sfnt_dispose(font)
        in
            errors
        end
