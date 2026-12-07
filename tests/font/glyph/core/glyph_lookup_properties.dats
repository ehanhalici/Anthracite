#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/core/glyph_lookup_contracts.sats"

fun glyph_metadata_parse_t(b: !Buf, gdef: OtChild, font: int, glyphs: int): GlyphMetadataRead = let
    val () = buf_index_borrow(b)
    val r = glyph_metadata_parse(b, gdef, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun kind_code(k: GdefGlyphKind): int =
    case+ k of
    | GlyphUnclassified() => 0
    | GlyphBase() => 1
    | GlyphLigature() => 2
    | GlyphMark() => 3
    | GlyphComponent() => 4

(* A glyph id outside 0..65535 is no glyph of any font: not found, as the property table reports it. *)
fun property_t(m: !GlyphMetadata, glyph: int): GlyphPropertyView = let
    val g = airlock_int(glyph)
in
    if g < 0 then
        @{found = false, property = @{kind = GlyphUnclassified(), attachment = 0}}
    else if g > 65535 then
        @{found = false, property = @{kind = GlyphUnclassified(), attachment = 0}}
    else
        glyph_metadata_property(m, g)
end

fun expect(m: !GlyphMetadata, glyph: int, kind: int, attachment: int): Nat = let
    val v = property_t(m, glyph)
in
    if v.found
        andalso ieq(kind_code(v.property.kind), kind)
        andalso ieq(v.property.attachment, attachment)
    then
        0
    else
        1
end

fun properties(b: !Buf): Nat = let
    val m = lookup_test_metadata(b, 3, 128)
    val info = glyph_metadata_info(m)
    and caps = glyph_metadata_capabilities(m)
    val outside = property_t(m, 128)
    and negative = property_t(m, ~1)
    val errors =
        expect(m, 0, 0, 0)
            + expect(m, 10, 1, 0)
            + expect(m, 11, 2, 0)
            + expect(m, 12, 3, 1)
            + expect(m, 13, 4, 0)
            + expect(m, 14, 0, 0)
            + expect(m, 15, 3, 2)
    val ok =
        ieq(info.font, 3)
            andalso ieq(info.glyphs, 128)
            andalso caps.classes
            andalso caps.attachments
            andalso ieq(caps.markSets, 1)
            andalso not(outside.found orelse negative.found)
    val () = glyph_metadata_dispose(m)
in
    (errors + test_miss(ok))
end

fun reject(b: !Buf, child: OtChild, font: int, glyphs: int): Nat =
    case+ glyph_metadata_parse_t(b, child, font, glyphs) of
    | ~GlyphMetadataRejected(e) => 0
    | ~GlyphMetadataAccepted(m) => let
            val () = glyph_metadata_dispose(m)
        in
            1
        end

fun cuts{n:nat} .<n>. (n: int(n), b: !Buf, length: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else
        cuts(
            n - 1,
            b,
            (length + 1),
            (acc
                + reject(
                    b,
                    @{kind = ChildPresent(), span = @{offset = 8, length = length}},
                    3,
                    128
                ))
        )

fun maximum(b: !Buf): Nat =
    case+ glyph_metadata_parse_t(
        b,
        @{kind = ChildMissing(), span = @{offset = 0, length = 0}},
        3,
        WORD16_MAX_VALUE
    ) of
    | ~GlyphMetadataRejected(e) => 1
    | ~GlyphMetadataAccepted(m) => let
            val errors = expect(m, 65534, 0, 0)
            val outside = property_t(m, WORD16_MAX_VALUE)
            val caps = glyph_metadata_capabilities(m)
            val () = glyph_metadata_dispose(m)
        in
            (errors
                + test_miss(not(outside.found orelse caps.classes orelse caps.attachments)
                    andalso ieq(caps.markSets, 0)))
        end

implement lookup_test_properties() = let
    val b = lookup_test_fixture(0)
    val present: OtChild = @{kind = ChildPresent(), span = @{offset = 8, length = 60}}
    val errors =
        properties(b)
            + cuts(60, b, 0, 0)
            + maximum(b)
            + reject(b, present, ~1, 128)
            + reject(b, present, 3, 0)
            + reject(b, present, 3, WORD16_MODULUS)
            + reject(b, @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}, 3, 128)
    val () = ot_fixture_put16(b, 20, 5)
    val malformed = reject(b, present, 3, 128)
    val () = buf_free(b)
in
    errors + malformed
end
