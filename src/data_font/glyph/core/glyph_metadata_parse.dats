#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_header.sats"
staload "data_font/opentype/definition/gdef_classes.sats"
staload "data_font/opentype/definition/gdef_marks.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata_work.sats"
staload "data_font/glyph/core/glyph_metadata.sats"

fun marks{n,g:nat | g <= 65535}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    c: GdefClassMetadata,
    font: int,
    glyphs: int(g)
): GlyphMetadataRead =
    case+ gdef_marks_parse_n(b, h, glyphs) of
    | ~GdefMarksRejected(e) => GlyphMetadataRejected(e)
    | ~GdefMarksAccepted(sets) =>
        GlyphMetadataAccepted(GlyphMetadataBox(glyph_metadata_build(b, c, sets, font, glyphs)))

fun classes{n,g:nat | g <= 65535}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    font: int,
    glyphs: int(g)
): GlyphMetadataRead =
    case+ gdef_classes_parse_n(b, h, glyphs) of
    | ~GdefClassRejected(e) => GlyphMetadataRejected(e)
    | ~GdefClassAccepted(c) => marks(b, h, c, font, glyphs)

fun header{n,o,l,g:nat | o + l <= n; g <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    font: int,
    glyphs: int(g)
): GlyphMetadataRead =
    case+ gdef_header_parse_n(b, s) of
    | ~GdefHeaderRejectedOf(e) => GlyphMetadataRejected(e)
    | ~GdefHeaderAcceptedOf(h) => classes(b, h, font, glyphs)

fun accepted{n,g:nat | g <= 65535}(
    b: !BufN(n),
    gdef: OtChildOf(n),
    font: int,
    glyphs: int(g)
): GlyphMetadataRead =
    case+ gdef.kind of
    | ChildInvalid() => GlyphMetadataRejected(ot_error(OtBounds(), gdef.span))
    | ChildPresent() => header(b, gdef.span, font, glyphs)
    | ChildMissing() => GlyphMetadataAccepted(GlyphMetadataBox(glyph_metadata_build(
            b,
            glyph_metadata_empty_classes(),
            GdefNoMarks(bufn_len(b)),
            font,
            glyphs
        )))

(* The glyph count is a uint16 and above zero by the type of this face; a negative font is rejected. *)
implement glyph_metadata_parse_at(b, gdef, font, glyphs) =
    if ilt(font, 0) then
        GlyphMetadataRejected(ot_error(OtGlyphDomain(), gdef.span))
    else
        accepted(b, gdef, font, glyphs)

(* The glyph count is a uint16 by its type; zero is rejected, as is a negative font. *)
implement glyph_metadata_parse_n(b, gdef, font, glyphs) =
    if glyphs < 1 then
        GlyphMetadataRejected(ot_error(OtGlyphDomain(), gdef.span))
    else
        glyph_metadata_parse_at(b, gdef, font, glyphs)

(* The public face: the child is bound to the image once; one outside it is rejected (OtBounds). The
   glyph count of a plain int enters the typed face here, once, inside the uint16 domain. *)
fun domain_rejected(gdef: OtChild): GlyphMetadataRead =
    GlyphMetadataRejected(ot_error(OtGlyphDomain(), gdef.span))

fun parse_bound{n:nat}(b: !BufN(n), gdef: OtChild, font: int, glyphs: int): GlyphMetadataRead = let
    val s = ot_span_lift(gdef.span)
    val empty: OtChildOf(n) = @{kind = gdef.kind, span = @{offset = 0, length = 0}}
    val g = ot_glyph_domain_of(glyphs)
in
    if g < 1 then
        domain_rejected(gdef)
    else if ilt(font, 0) then
        domain_rejected(gdef)
    else
        case+ gdef.kind of
        | ChildPresent() =>
            if ot_span_in(bufn_len(b), s) then
                glyph_metadata_parse_at(b, @{kind = gdef.kind, span = s}, font, g)
            else
                GlyphMetadataRejected(ot_error(OtBounds(), gdef.span))
        | ChildMissing() => glyph_metadata_parse_at(b, empty, font, g)
        | ChildInvalid() => GlyphMetadataRejected(ot_error(OtBounds(), gdef.span))
end

implement glyph_metadata_parse(b, gdef, font, glyphs) = parse_bound(b, gdef, font, glyphs)
