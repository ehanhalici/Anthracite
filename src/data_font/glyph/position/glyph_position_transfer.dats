#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"

(* Row n - left is below n while left rows remain, so the index is counted down from n and never incremented. *)
fun copy{n,k:nat | k <= n} .<k>. (
    n: int(n),
    left: int(k),
    s: !GlyphStorage(n),
    cache: !GlyphPositionCache(n)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = glyph_position_cache_set(cache, n - left, glyph_storage_position(s, n - left))
    in
        copy(n, left - 1, s, cache)
    end

fun commit{n,k:nat | k <= n} .<k>. (
    n: int(n),
    left: int(k),
    cache: !GlyphPositionCache(n),
    s: !GlyphStorage(n)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = glyph_storage_set_position(s, n - left, glyph_position_cache_get(cache, n - left))
    in
        commit(n, left - 1, cache, s)
    end

implement glyph_position_cache_copy{n}(s, cache) = let
    val count = glyph_storage_count(s)
in
    copy(count, count, s, cache)
end

implement glyph_position_cache_commit{n}(cache, s) = let
    val count = glyph_storage_count(s)
in
    commit(count, count, cache, s)
end
