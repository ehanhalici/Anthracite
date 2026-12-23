#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pairs.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"

fn change{nb:nat}{n:nat}(
    b: !BufN(nb),
    scale: GlyphScaleIn,
    cache: !GlyphPositionCache(n),
    query: GposPairView,
    first: GlyphNode(n),
    second: GlyphNode(n),
    next: GlyphLinkId
):<1> GlyphPairStep = let
    val a = glyph_position_value(b, scale, query.first, glyph_position_cache_get(cache, first))
    val c = glyph_position_value(b, scale, query.second, glyph_position_cache_get(cache, second))
    val status = (
        if glyph_position_ready(a.status) then
            c.status
        else
            a.status
    ): GlyphPositionStatus
    val () =
        if glyph_position_ready(status) then let
            val () = glyph_position_cache_set(cache, first, a.value)
        in
            glyph_position_cache_set(cache, second, c.value)
        end else
            ()
in
    @{status = status, next = next, matched = true}
end

implement glyph_position_pair_apply(b, t, s, scale, cache, first, second, core) = let
    val second_core = glyph_storage_core(s, second)
    val query = gpos_pair_query_bound(b, t, core.glyph, second_core.glyph)
    val first_links = glyph_storage_links(s, first)
    and second_links = glyph_storage_links(s, second)
    val next =
        case+ query.progress of
        | PairContinueSecond() => second
        | PairContinueFollowing() => second_links.next
in
    if query.matched then
        change(b, scale, cache, query, first, second, next)
    else
        @{status = PositionReady(), next = first_links.next, matched = false}
end
