#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_header.sats"
staload "data_font/opentype/definition/gdef_classes.sats"
staload "data_font/opentype/definition/gdef_marks.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata_work.sats"
staload "data_font/glyph/core/glyph_metadata.sats"

fn marks{n,g:nat | 0 < g; g <= 65535}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    c: GdefClassMetadataOf(n),
    font: FaceId,
    glyphs: int(g)
):<1> GlyphMetadataBoundRead(n) =
    case+ gdef_marks_parse_bound(b, h, glyphs) of
    | ~GdefMarksBoundRejected(e) => GlyphMetadataBoundRejected(e)
    | ~GdefMarksBoundAccepted(sets) =>
        GlyphMetadataBoundAccepted(glyph_metadata_build(b, c, sets, font, glyphs))

fn classes{n,g:nat | 0 < g; g <= 65535}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    font: FaceId,
    glyphs: int(g)
):<1> GlyphMetadataBoundRead(n) =
    case+ gdef_classes_parse_n(b, h, glyphs) of
    | ~GdefClassRejected(e) => GlyphMetadataBoundRejected(e)
    | ~GdefClassAccepted(c) => marks(b, h, c, font, glyphs)

fn header{n,o,l,g:nat | o + l <= n; 0 < g; g <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    font: FaceId,
    glyphs: int(g)
):<1> GlyphMetadataBoundRead(n) =
    case+ gdef_header_parse_n(b, s) of
    | ~GdefHeaderRejectedOf(e) => GlyphMetadataBoundRejected(e)
    | ~GdefHeaderAcceptedOf(h) => classes(b, h, font, glyphs)

implement glyph_metadata_unclassified(b, font, glyphs) =
    glyph_metadata_build(
        b,
        glyph_metadata_empty_classes(bufn_capacity(b)),
        GdefNoMarks(bufn_capacity(b)),
        font,
        glyphs
    )

implement glyph_metadata_parse_of(b, gdef, font, glyphs) =
    case+ gdef.kind of
    | ChildInvalid() => GlyphMetadataBoundRejected(ot_error(OtBounds(), gdef.span))
    | ChildPresent() => header(b, gdef.span, font, glyphs)
    | ChildMissing() => GlyphMetadataBoundAccepted(glyph_metadata_unclassified(b, font, glyphs))
