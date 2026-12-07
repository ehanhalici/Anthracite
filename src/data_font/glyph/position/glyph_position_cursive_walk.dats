#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/core/glyph_neighbor_types.sats"
staload "data_font/glyph/core/glyph_neighbor_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_filter.sats"
staload "data_font/glyph/position/glyph_position_anchor.sats"
staload "data_font/glyph/position/glyph_position_cursive_work.sats"

fun linked{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposCursiveOf(m),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    f: OtLookupFlags,
    d: GlyphPositionDirection,
    first: int,
    second: GlyphNode(n)
): GlyphCursiveStep =
    case+ glyph_storage_node(s, first) of
    | @{found = false, at = _} => @{status = PositionReference(), matched = false}
    | @{found = true, at = at} =>
        glyph_position_cursive_step(b, t, s, meta, scale, c, f, d, at, second)

fun candidate{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposCursiveOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    c: !GlyphPositionCache(n),
    node: GlyphNode(n),
    core: &GlyphCore
): GlyphCursiveStep =
    if not(glyph_position_eligible(b, metadata, f, set, selection, core)) then
        @{status = PositionReady(), matched = false}
    else let
        val v = glyph_neighbor_search(b, metadata, s, meta, f, set, node, GlyphBackward())
    in
        case+ v.status of
        | NeighborFound() =>
            if glyph_pass_selected(selection, v.core.mask) then
                linked(b, t, s, meta, scale, c, f, d, v.node, node)
            else
                @{status = PositionReady(), matched = false}
        | NeighborEnd() => @{status = PositionReady(), matched = false}
        | NeighborNode() => @{status = PositionReference(), matched = false}
        | NeighborDomain() => @{status = PositionDomain(), matched = false}
        | NeighborReference() => @{status = PositionReference(), matched = false}
    end

(* One node's contribution to the match count: 1 when a pair was applied, else 0. *)
fun contribution(step: GlyphCursiveStep): GlyphBit = if step.matched then 1 else 0

(* Every visited node takes at most one from the unmatched count, which starts at live and is never below the
   hops left; the match count is live - unmatched, so no counter is ever incremented. *)
fun walk{nb:nat}{m:nat | m <= nb}{n,live,k,u,gm:nat | k <= u; u <= live; gm <= nb} .<k>. (
    live: int(live),
    left: int(k),
    b: !BufN(nb),
    t: !GposCursiveOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    d: GlyphPositionDirection,
    c: !GlyphPositionCache(n),
    node: GlyphLink(n),
    unmatched: int(u)
): GlyphPositionWalk =
    if node < 0 then
        @{status = PositionReady(), matches = live - unmatched}
    else if left = 0 then
        @{status = PositionReference(), matches = 0}
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => @{status = PositionReference(), matches = 0}
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val links = glyph_storage_links(s, at)
                val step =
                    candidate(b, t, metadata, s, meta, scale, f, set, selection, d, c, at, core)
            in
                if not(glyph_position_ready(step.status)) then
                    @{status = step.status, matches = 0}
                else
                    walk(
                        live,
                        left - 1,
                        b,
                        t,
                        metadata,
                        s,
                        meta,
                        scale,
                        f,
                        set,
                        selection,
                        d,
                        c,
                        links.next,
                        unmatched - contribution(step)
                    )
            end

implement glyph_position_cursive_walk(b, t, m, s, meta, scale, f, set, selection, d, c) = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} =>
        walk(live, live, b, t, m, s, meta, scale, f, set, selection, d, c, ~1, live)
    | @{at = true, done = _, node = first} =>
        walk(live, live, b, t, m, s, meta, scale, f, set, selection, d, c, first, live)
    | @{at = false, done = false, node = _} => @{status = PositionReference(), matches = 0}
end
