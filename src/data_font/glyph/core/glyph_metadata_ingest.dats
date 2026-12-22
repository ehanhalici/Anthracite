#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/private/ot_filled_table.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_classes.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata_work.sats"

fun read{m,k:nat | k <= m}{n,i:nat | i <= n; n <= 65535} .<n-i>. (
    b: !BufN(m),
    c: &GdefClassMetadataOf(k),
    rows: GlyphPropertyRows(n, i)
):<1> GlyphPropertyRows(n, n) = let
    val+ OtFilledTable(data, count, filled) = rows
in
    if filled = count then
        rows
    else let
        val kind = gdef_glyph_kind_n(b, c, filled)
        val attachment = gdef_mark_attachment_n(b, c, filled)
        val property: GlyphProperty = @{kind = kind, attachment = attachment}
    in
        read(b, c, glyph_property_rows_append(rows, property))
    end
end

implement glyph_property_rows_read{n,k}{g}(b, c, glyphs) = let
    var cc: GdefClassMetadataOf(k) = c
in
    read(b, cc, glyph_property_rows_make(glyphs))
end

implement glyph_metadata_build{n,m,k}{g}(b, c, marks, font, glyphs) = let
    val info: GlyphMetadataInfoOf(g) = @{
        font = font,
        glyphs = glyphs,
        classes = c.defined,
        attachments = c.attachmentDefined,
        source = GlyphClassesGdef()
    }
    val rows = glyph_property_rows_read(b, c, glyphs)
in
    GlyphMetadata(info, rows, marks)
end
