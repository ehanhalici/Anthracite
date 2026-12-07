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

(* The sets are bound to the image they were read from, which the parser (a frozen face) does not state
   in the type: the length they carry is compared with the image once here. *)
fun sized_fits{n,k:nat}(b: !BufN(n), k: int(k)): bool(k <= n) = k <= bufn_capacity(b)

fun sized{n,k,g:nat | g <= 65535}(
    b: !BufN(n),
    c: GdefClassMetadata,
    sets: GdefMarkSetsOf(k),
    font: int,
    glyphs: int(g),
    span: OtSpan
): GlyphMetadataBoundRead(n) =
    if sized_fits(b, gdef_mark_image(sets)) then
        GlyphMetadataBoundAccepted(glyph_metadata_build(b, c, sets, font, glyphs))
    else let
        val () = gdef_marks_dispose(sets)
    in
        GlyphMetadataBoundRejected(ot_error(OtBounds(), span))
    end

fun marks{n,g:nat | g <= 65535}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    c: GdefClassMetadata,
    font: int,
    glyphs: int(g)
): GlyphMetadataBoundRead(n) =
    case+ gdef_marks_parse_n(b, h, glyphs) of
    | ~GdefMarksRejected(e) => GlyphMetadataBoundRejected(e)
    | ~GdefMarksAccepted(sets) => sized(b, c, sets, font, glyphs, h.span)

fun classes{n,g:nat | g <= 65535}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    font: int,
    glyphs: int(g)
): GlyphMetadataBoundRead(n) =
    case+ gdef_classes_parse_n(b, h, glyphs) of
    | ~GdefClassRejected(e) => GlyphMetadataBoundRejected(e)
    | ~GdefClassAccepted(c) => marks(b, h, c, font, glyphs)

fun header{n,o,l,g:nat | o + l <= n; g <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    font: int,
    glyphs: int(g)
): GlyphMetadataBoundRead(n) =
    case+ gdef_header_parse_n(b, s) of
    | ~GdefHeaderRejectedOf(e) => GlyphMetadataBoundRejected(e)
    | ~GdefHeaderAcceptedOf(h) => classes(b, h, font, glyphs)

fun accepted{n,g:nat | g <= 65535}(
    b: !BufN(n),
    gdef: OtChildOf(n),
    font: int,
    glyphs: int(g)
): GlyphMetadataBoundRead(n) =
    case+ gdef.kind of
    | ChildInvalid() => GlyphMetadataBoundRejected(ot_error(OtBounds(), gdef.span))
    | ChildPresent() => header(b, gdef.span, font, glyphs)
    | ChildMissing() => GlyphMetadataBoundAccepted(glyph_metadata_build(
            b,
            glyph_metadata_empty_classes(),
            GdefNoMarks(bufn_len(b)),
            font,
            glyphs
        ))

(* A negative font is rejected; the glyph count is a uint16 and above zero by the type of this face. *)
fun bound_at{n,g:nat | 0 < g; g <= 65535}(
    b: !BufN(n),
    gdef: OtChildOf(n),
    font: int,
    glyphs: int(g)
): GlyphMetadataBoundRead(n) =
    if ilt(font, 0) then
        GlyphMetadataBoundRejected(ot_error(OtGlyphDomain(), gdef.span))
    else
        accepted(b, gdef, font, glyphs)

fun boxed{n:nat}(read: GlyphMetadataBoundRead(n)): GlyphMetadataRead =
    case+ read of
    | ~GlyphMetadataBoundRejected(e) => GlyphMetadataRejected(e)
    | ~GlyphMetadataBoundAccepted(m) => GlyphMetadataAccepted(GlyphMetadataBox(m))

implement glyph_metadata_parse_at(b, gdef, font, glyphs) = boxed(bound_at(b, gdef, font, glyphs))

(* The glyph count is a uint16 by its type; zero is rejected, as is a negative font. *)
implement glyph_metadata_parse_of(b, gdef, font, glyphs) =
    if glyphs < 1 then
        GlyphMetadataBoundRejected(ot_error(OtGlyphDomain(), gdef.span))
    else
        bound_at(b, gdef, font, glyphs)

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
