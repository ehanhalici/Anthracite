#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_graph_types.sats"
staload "data_font/glyph/position/glyph_position_graph.sats"

fun walk{n,r:nat | r <= SZ_MAX} .<r>. (
    left: int(r),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    cache: !GlyphPositionCache(n),
    g: !GlyphPositionGraph(n),
    d: GlyphPositionDirection,
    node: GlyphLink(n),
    pen: @{x = GlyphWalkSum(r), y = GlyphWalkSum(r)}
):<1> GlyphPositionStatus =
    if node < 0 then
        PositionReady()
    else if left = 0 then
        PositionReference()
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => PositionReference()
        | @{found = true, at = at} => let
                val p = glyph_position_cache_get(cache, at)
                val next: @{x = GlyphWalkSum(r - 1), y = GlyphWalkSum(r - 1)} = @{
                    x = llint_add(pen.x, g1int2int_int_llint(p.xAdvance)),
                    y = llint_add(pen.y, g1int2int_int_llint(p.yAdvance))
                }
                val origin: GlyphPositionOrigin =
                    case+ d of
                    | PositionLTR() => @{x = pen.x, y = pen.y}
                    | PositionRTL() => @{x = next.x, y = next.y}
                val () = glyph_position_graph_set_origin(g, at, origin)
                val links = glyph_storage_links(s, at)
            in
                walk(left - 1, s, meta, cache, g, d, links.next, next)
            end

implement glyph_position_graph_prefix(s, meta, c, g, d) = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} => walk(live, s, meta, c, g, d, ~1, @{x = 0LL, y = 0LL})
    | @{at = true, done = _, node = first} =>
        walk(live, s, meta, c, g, d, first, @{x = 0LL, y = 0LL})
    | @{at = false, done = false, node = _} => PositionReference()
end
