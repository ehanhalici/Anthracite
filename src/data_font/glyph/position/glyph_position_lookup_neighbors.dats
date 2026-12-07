#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/core/glyph_neighbor_types.sats"
staload "data_font/glyph/core/glyph_neighbor_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_anchor.sats"
staload "data_font/glyph/position/glyph_position_cursive_work.sats"
staload "data_font/glyph/position/glyph_position_pair_work.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"
staload "data_font/glyph/position/glyph_position_lookup_work.sats"

fun neighbor_status(status: GlyphNeighborStatus): GlyphPositionStatus =
    case+ status of
    | NeighborFound() => PositionReady()
    | NeighborEnd() => PositionReady()
    | NeighborDomain() => PositionDomain()
    | NeighborReference() => PositionReference()
    | NeighborNode() => PositionReference()

fun paired{nb:nat}{m:nat | m <= nb}{n:nat}(
    b: !BufN(nb),
    t: !GposPairsOf(m),
    s: !GlyphStorage(n),
    scale: GlyphScale,
    c: !GlyphPositionCache(n),
    node: GlyphNode(n),
    second: int,
    core: &GlyphCore
): GlyphPairStep =
    case+ glyph_storage_node(s, second) of
    | @{found = false, at = _} => @{status = PositionReference(), next = ~1, matched = false}
    | @{found = true, at = at} => glyph_position_pair_apply(b, t, s, scale, c, node, at, core)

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
    second: GlyphNode(n),
    next: GlyphLinkId
): GlyphPairStep =
    case+ glyph_storage_node(s, first) of
    | @{found = false, at = _} => @{status = PositionReference(), next = next, matched = false}
    | @{found = true, at = at} => let
            val a = glyph_position_cursive_step(b, t, s, meta, scale, c, f, d, at, second)
        in
            @{status = a.status, next = next, matched = a.matched}
        end

implement glyph_position_lookup_pair(
    b,
    t,
    m,
    s,
    meta,
    scale,
    c,
    f,
    set,
    selection,
    node,
    core,
    next
) = let
    val v = glyph_neighbor_search(b, m, s, meta, f, set, node, GlyphForward())
in
    case+ v.status of
    | NeighborFound() =>
        if glyph_pass_selected(selection, v.core.mask) then
            paired(b, t, s, scale, c, node, v.node, core)
        else
            @{status = PositionReady(), next = next, matched = false}
    | NeighborEnd() => @{status = PositionReady(), next = next, matched = false}
    | NeighborDomain() => @{status = PositionDomain(), next = next, matched = false}
    | NeighborReference() => @{status = PositionReference(), next = next, matched = false}
    | NeighborNode() => @{status = PositionReference(), next = next, matched = false}
end

implement glyph_position_lookup_cursive(
    b,
    t,
    m,
    s,
    meta,
    scale,
    c,
    f,
    set,
    selection,
    d,
    node,
    next
) = let
    val v = glyph_neighbor_search(b, m, s, meta, f, set, node, GlyphBackward())
in
    case+ v.status of
    | NeighborFound() =>
        if glyph_pass_selected(selection, v.core.mask) then
            linked(b, t, s, meta, scale, c, f, d, v.node, node, next)
        else
            @{status = PositionReady(), next = next, matched = false}
    | NeighborEnd() => @{status = PositionReady(), next = next, matched = false}
    | NeighborDomain() => @{status = PositionDomain(), next = next, matched = false}
    | NeighborReference() => @{status = PositionReference(), next = next, matched = false}
    | NeighborNode() => @{status = PositionReference(), next = next, matched = false}
end
