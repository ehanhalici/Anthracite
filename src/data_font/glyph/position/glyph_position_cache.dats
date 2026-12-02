#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"

implement glyph_position_cache_make(count) = let
    val rows = mem_array_make_elt<GlyphPosition>(g1int2uint_int_size(count), glyph_position_empty())
in
    GlyphPositionCache(rows, count)
end

implement glyph_position_cache_get{n}(cache, index) = let
    val+ GlyphPositionCache(rows, count) = cache
in
    arrayptr_get_at<GlyphPosition>(rows, g1int2uint_int_size(index))
end

implement glyph_position_cache_set{n}(cache, index, value) = let
    val+ GlyphPositionCache(rows, count) = cache
in
    arrayptr_set_at<GlyphPosition>(rows, g1int2uint_int_size(index), value)
end

implement glyph_position_cache_dispose(cache) = let
    val+ ~GlyphPositionCache(rows, count) = cache
in
    mem_array_free(rows, i2sz(count))
end
