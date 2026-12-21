#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_marks.sats"
staload "data_font/opentype/tables/opentype_lookup_flags.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"

fn member{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    marks: !GdefMarkSetsOf(m),
    f: OtLookupFlags,
    set: natLte(65535),
    glyph: natLte(65535),
    k: GdefGlyphKind
):<1> bool =
    case+ k of
    | GlyphMark() =>
        if f.ignoreMarks orelse not(f.useMarkSet) then
            true
        else
            gdef_mark_contains_n{nb,m}(b, marks, set, glyph)
    | GlyphUnclassified() => true
    | GlyphBase() => true
    | GlyphLigature() => true
    | GlyphComponent() => true

fn allows{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    metadata: !GlyphMetadataOf(m),
    f: OtLookupFlags,
    set: natLte(65535),
    glyph: natLte(65535),
    property: GlyphPropertyView
):<1> bool = let
    val+ GlyphMetadata(info, rows, marks) = metadata
in
    property.found
        andalso not(ot_lookup_skips_context(
            f,
            property.property.kind,
            property.property.attachment,
            member{nb,m}(b, marks, f, set, glyph, property.property.kind)
        ))
end

implement glyph_metadata_allows_glyph(b, metadata, f, set, glyph, kind) =
    allows(b, metadata, f, set, glyph, glyph_metadata_glyph_property_of(metadata, glyph, kind))

implement glyph_metadata_allows_core(b, metadata, f, set, core) =
    glyph_metadata_allows_glyph(b, metadata, f, set, core.glyph, core.unicodeKind)
