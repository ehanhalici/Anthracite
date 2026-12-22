(* The glyph metadata of a fixture's GDEF: the child is bound to the image once and one outside it
   is rejected (OtBounds); a glyph count or face id outside its range is OtGlyphDomain. *)
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
#include "font/opentype/tables/opentype_doors.hats"

fn glyph_metadata_child{n:nat}(b: !BufN(n), gdef: OtChild): Option_vt(OtChildOf(n)) =
    case+ gdef.kind of
    | ChildPresent() => ot_child_bind{n}(bufn_len(b), gdef)
    | ChildMissing() => Some_vt(@{kind = gdef.kind, span = @{offset = 0, length = 0}})
    | ChildInvalid() => None_vt()

fn glyph_metadata_parse{n:nat}(
    b: !BufN(n),
    gdef: OtChild,
    font: int,
    glyphs: int
): GlyphMetadataRead = let
    val g = ot_glyph_domain_of(glyphs)
    val i = ot_face_id_of(font)
in
    if g < 1 then
        GlyphMetadataRejected(ot_error(OtGlyphDomain(), gdef.span))
    else if i < 1 then
        GlyphMetadataRejected(ot_error(OtGlyphDomain(), gdef.span))
    else
        case+ glyph_metadata_child(b, gdef) of
        | ~None_vt() => GlyphMetadataRejected(ot_error(OtBounds(), gdef.span))
        | ~Some_vt(child) =>
            case+ glyph_metadata_parse_of(b, child, i, g) of
            | ~GlyphMetadataBoundRejected(e) => GlyphMetadataRejected(e)
            | ~GlyphMetadataBoundAccepted(m) => GlyphMetadataAccepted(GlyphMetadataBox(m))
end

(* The same over the fixture's buffer. *)
fn glyph_metadata_parse_t(b: !Buf, gdef: OtChild, font: int, glyphs: int): GlyphMetadataRead = let
    val () = buf_index_borrow(b)
    val r = glyph_metadata_parse(b, gdef, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end
