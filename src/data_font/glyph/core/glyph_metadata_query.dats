#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_marks.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata_work.sats"
staload "data_font/glyph/core/glyph_metadata.sats"

implement glyph_metadata_info_of(metadata) = let
    val+ GlyphMetadata(info, rows, marks) = metadata
in
    info
end

implement glyph_metadata_capabilities_of(metadata) = let
    val+ GlyphMetadata(info, rows, marks) = metadata
in
    @{
        classes = glyph_metadata_has_classes_of(metadata),
        attachments = info.attachments,
        markSets = gdef_mark_set_count(marks)
    }
end

(* The property table holds one row per glyph of the font (n = info.glyphs), so a glyph is
   parsed once against it; a glyph outside the font is reported as not found. *)
implement glyph_metadata_property_of(metadata, glyph) = let
    val+ GlyphMetadata(info, rows, marks) = metadata
    val n = glyph_property_rows_count(rows)
    val g = airlock_int(glyph)
    val missing: GlyphPropertyView = @{
        found = false,
        property = @{kind = GlyphUnclassified(), attachment = 0}
    }
in
    if g >= 0 then (
        if g < n then let
            val property = glyph_property_rows_get(rows, g)
        in
            @{found = true, property = property}
        end else
            missing
    ) else
        missing
end

implement glyph_metadata_image(metadata) = let
    val+ GlyphMetadata(info, rows, marks) = metadata
in
    gdef_mark_image(marks)
end

implement glyph_metadata_hollow(image, font) = let
    val info: GlyphMetadataInfo = @{
        font = font,
        glyphs = 0,
        classes = false,
        attachments = false,
        source = GlyphClassesGdef()
    }
in
    GlyphMetadata(info, glyph_property_rows_make(0), GdefNoMarks(image))
end

implement glyph_metadata_dispose_of(metadata) = let
    val+ ~GlyphMetadata(info, rows, marks) = metadata
    val () = glyph_property_rows_dispose(rows)
in
    gdef_marks_dispose(marks)
end

(* The holder opens its metadata where it reads it. *)
implement glyph_metadata_info(metadata) = let
    val+ GlyphMetadataBox(inner) = metadata
in
    glyph_metadata_info_of(inner)
end

implement glyph_metadata_capabilities(metadata) = let
    val+ GlyphMetadataBox(inner) = metadata
in
    glyph_metadata_capabilities_of(inner)
end

implement glyph_metadata_property(metadata, glyph) = let
    val+ GlyphMetadataBox(inner) = metadata
in
    glyph_metadata_property_of(inner, glyph)
end

implement glyph_metadata_dispose(metadata) = let
    val+ ~GlyphMetadataBox(inner) = metadata
in
    glyph_metadata_dispose_of(inner)
end

fun clone_rows{n,i:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    source: !GlyphPropertyRows(n, n),
    count: int(n),
    copy: GlyphPropertyRows(n, i),
    at: int(i)
): GlyphPropertyRows(n, n) =
    if at >= count then
        copy
    else
        clone_rows(
            source,
            count,
            glyph_property_rows_append(copy, glyph_property_rows_get(source, at)),
            at + 1
        )

implement glyph_metadata_retarget(image, metadata) = let
    val+ GlyphMetadata(info, rows, marks) = metadata
    val count = glyph_property_rows_count(rows)
in
    if gdef_mark_set_count(marks) > 0 then
        glyph_metadata_hollow(image, info.font)
    else
        GlyphMetadata(
            info,
            clone_rows(rows, count, glyph_property_rows_make(count), 0),
            GdefNoMarks(image)
        )
end
