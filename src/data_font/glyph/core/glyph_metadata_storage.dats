#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
#include "data_font/private/ot_filled_table.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata_work.sats"

implement glyph_property_rows_make(count) = let
    val empty: GlyphProperty = @{kind = GlyphUnclassified(), attachment = 0}
in
    ot_filled_table_make<GlyphProperty>(count, empty)
end

implement glyph_property_rows_append(cache, v) = ot_filled_table_append<GlyphProperty>(cache, v)

implement glyph_property_rows_count(cache) = ot_filled_table_count<GlyphProperty>(cache)

implement glyph_property_rows_get(cache, index) = ot_filled_table_get<GlyphProperty>(cache, index)

implement glyph_property_rows_dispose(cache) = ot_filled_table_dispose<GlyphProperty>(cache)
