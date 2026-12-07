#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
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
staload "data_font/glyph/position/glyph_position_pair_work.sats"

fun paired{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposPairsOf(m),
    s: !GlyphStorage(n),
    scale: GlyphScale,
    cache: !GlyphPositionCache(n),
    node: GlyphNode(n),
    second: int,
    core: &GlyphCore
): GlyphPairStep =
    case+ glyph_storage_node(s, second) of
    | @{found = false, at = _} => @{status = PositionReference(), next = ~1, matched = false}
    | @{found = true, at = at} => glyph_position_pair_apply(b, t, s, scale, cache, node, at, core)

fun chosen{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposPairsOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    cache: !GlyphPositionCache(n),
    node: GlyphNode(n),
    core: &GlyphCore,
    next: GlyphLinkId
): GlyphPairStep = let
    val neighbor = glyph_neighbor_search(b, metadata, s, meta, f, set, node, GlyphForward())
in
    case+ neighbor.status of
    | NeighborFound() =>
        if glyph_pass_selected(selection, neighbor.core.mask) then
            paired(b, t, s, scale, cache, node, neighbor.node, core)
        else
            @{status = PositionReady(), next = next, matched = false}
    | NeighborEnd() => @{status = PositionReady(), next = next, matched = false}
    | NeighborDomain() => @{status = PositionDomain(), next = next, matched = false}
    | NeighborReference() => @{status = PositionReference(), next = next, matched = false}
    | NeighborNode() => @{status = PositionReference(), next = ~1, matched = false}
end

fun candidate{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposPairsOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    cache: !GlyphPositionCache(n),
    node: GlyphNode(n),
    core: &GlyphCore,
    next: GlyphLinkId
): GlyphPairStep =
    if glyph_position_eligible(b, metadata, f, set, selection, core) then
        chosen(b, t, metadata, s, meta, scale, f, set, selection, cache, node, core, next)
    else
        @{status = PositionReady(), next = next, matched = false}

(* One step's contribution to the match count: 1 when a pair was applied, else 0. *)
fun contribution(step: GlyphPairStep): GlyphBit = if step.matched then 1 else 0

(* Every visited node takes at most one from the unmatched count, which starts at live and is never below the hops
   left; the match count is live - unmatched, so no counter is ever incremented. *)
fun walk{nb:nat}{m:nat | m <= nb}{n,live,k,u,gm:nat | k <= u; u <= live; gm <= nb} .<k>. (
    live: int(live),
    left: int(k),
    b: !BufN(nb),
    t: !GposPairsOf(m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    cache: !GlyphPositionCache(n),
    node: GlyphLinkId,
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
                val result: GlyphPairStep = candidate(
                    b,
                    t,
                    metadata,
                    s,
                    meta,
                    scale,
                    f,
                    set,
                    selection,
                    cache,
                    at,
                    core,
                    links.next
                )
                val @{status = status, next = next, matched = matched} = result
            in
                if not(glyph_position_ready(status)) then
                    @{status = status, matches = 0}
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
                        cache,
                        next,
                        unmatched - contribution(result)
                    )
            end

implement glyph_position_pair_walk(b, t, m, s, meta, scale, f, set, selection, cache) = let
    val live = meta.live
in
    walk(live, live, b, t, m, s, meta, scale, f, set, selection, cache, meta.head, live)
end
