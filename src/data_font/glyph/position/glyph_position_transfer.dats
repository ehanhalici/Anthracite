#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"

fun copy{n,k,i:nat | i + k <= n} .<k>. (
    left: int(k),
    s: !GlyphStorage(n),
    cache: !GlyphPositionCache(n),
    i: int(i)
): void =
    if left = 0 then
        ()
    else let
        val () = glyph_position_cache_set(cache, i, glyph_storage_position(s, i))
    in
        copy(left - 1, s, cache, i + 1)
    end

fun commit{n,k,i:nat | i + k <= n} .<k>. (
    left: int(k),
    cache: !GlyphPositionCache(n),
    s: !GlyphStorage(n),
    i: int(i)
): void =
    if left = 0 then
        ()
    else let
        val () = glyph_storage_set_position(s, i, glyph_position_cache_get(cache, i))
    in
        commit(left - 1, cache, s, i + 1)
    end

implement glyph_position_cache_copy{n}(s, cache) = copy(glyph_storage_count(s), s, cache, 0)

implement glyph_position_cache_commit{n}(cache, s) = commit(glyph_storage_count(s), cache, s, 0)
