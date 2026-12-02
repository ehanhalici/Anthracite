#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"

implement glyph_metadata_unicode_of(metadata) = let
    val+ @GlyphMetadata(info, rows, marks) = metadata
    val next: GlyphMetadataInfo = @{
        font = info.font,
        glyphs = info.glyphs,
        classes = info.classes,
        attachments = info.attachments,
        source = GlyphClassesUnicode()
    }
    val () = info := next
    prval () = fold@(metadata)
in
    metadata
end

implement glyph_metadata_unicode(metadata) = let
    val+ @GlyphMetadataBox(inner) = metadata
    val () = inner := glyph_metadata_unicode_of(inner)
    prval () = fold@(metadata)
in
    metadata
end

implement glyph_metadata_has_classes_of(m) = let
    val info = glyph_metadata_info_of(m)
in
    info.classes
        orelse (
            case+ info.source of
            | GlyphClassesGdef() => false
            | GlyphClassesUnicode() => true
        )
end

implement glyph_metadata_run_ready_of(m, meta) = let
    val info = glyph_metadata_info_of(m)
in
    if info.classes then
        true
    else
        case+ info.source of
        | GlyphClassesGdef() => true
        | GlyphClassesUnicode() => (
                case+ meta.properties of
                | GlyphSourceRaw() => false
                | GlyphSourceUnicode() => true
            )
end

implement glyph_metadata_glyph_property_of(m, glyph, kind) = let
    val info = glyph_metadata_info_of(m)
    val property = glyph_metadata_property_of(m, glyph)
in
    if not(property.found) orelse info.classes then
        property
    else
        case+ info.source of
        | GlyphClassesGdef() => property
        | GlyphClassesUnicode() => @{
                found = true,
                property = @{kind = kind, attachment = property.property.attachment}
            }
end

implement glyph_metadata_core_property_of(m, core) =
    glyph_metadata_glyph_property_of(m, core.glyph, core.unicodeKind)

implement glyph_metadata_has_classes(m) = let
    val+ GlyphMetadataBox(inner) = m
in
    glyph_metadata_has_classes_of(inner)
end

implement glyph_metadata_run_ready(m, meta) = let
    val+ GlyphMetadataBox(inner) = m
in
    glyph_metadata_run_ready_of(inner, meta)
end

implement glyph_metadata_core_property(m, core) = let
    val+ GlyphMetadataBox(inner) = m
in
    glyph_metadata_core_property_of(inner, core)
end
