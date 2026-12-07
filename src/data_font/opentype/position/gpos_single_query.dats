#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"

implement gpos_single_query_bound{nb,m}(b, table, glyph) = let
    val+ GposSingleAt(info, cache) = table
in
    case+ info.encoding of
    | PositionUniform() => let
            val c = ot_coverage_index_bound{nb,m}(b, info.coverage, glyph)
        in
            if not(c.found) then
                @{matched = false, value = ot_value_zero()}
            else
                @{matched = true, value = ot_value_cache_get(cache, 0)}
        end
    | PositionIndexed() => let
            val slot = ot_coverage_slot_bound{nb,m}(b, info.coverage, glyph)
        in
            if slot.found then
                @{matched = true, value = ot_value_cache_get(cache, slot.at)}
            else
                @{matched = false, value = ot_value_zero()}
        end
end

implement gpos_single_dispose_of(table) = let
    val+ ~GposSingleAt(info, cache) = table
in
    ot_value_cache_dispose(cache)
end

implement gpos_single_glyphs_of(table) = let
    val+ GposSingleAt(info, cache) = table
in
    info.glyphs
end
