#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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

fun paired{nb:nat}{n:nat}(
    b: !BufN(nb),
    t: !GposPairs,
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

fun chosen{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposPairs,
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

fun candidate{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposPairs,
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

fun walk{nb:nat}{n,k:nat}{gm:nat | gm <= nb} .<k>. (
    left: int(k),
    b: !BufN(nb),
    t: !GposPairs,
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    cache: !GlyphPositionCache(n),
    node: int,
    matches: &int >> _
): GlyphPositionStatus =
    if ieq(node, ~1) then
        PositionReady()
    else if left = 0 then
        PositionReference()
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => PositionReference()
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
                val () =
                    if matched then
                        matches := iadd(matches, 1)
                    else
                        ()
            in
                if not(glyph_position_ready(status)) then
                    status
                else
                    walk(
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
                        matches
                    )
            end

implement glyph_position_pair_walk(b, t, m, s, meta, scale, f, set, selection, cache, matches) = let
    val live = meta.live
in
    walk(live, b, t, m, s, meta, scale, f, set, selection, cache, meta.head, matches)
end
