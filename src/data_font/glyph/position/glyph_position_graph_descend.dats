#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_graph_types.sats"
staload "data_font/glyph/position/glyph_position_graph.sats"
staload "data_font/glyph/position/glyph_position_graph_work.sats"

(* Each descent step claims one path slot: depth + left <= n keeps every pushed slot below n. *)
fun descend{n,r,d:nat | d + r <= n} .<r>. (
    left: int(r),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    c: !GlyphPositionCache(n),
    g: !GlyphPositionGraph(n),
    mode: GlyphPositionGraphMode,
    node: GlyphLinkId,
    depth: int(d)
): GlyphPositionPathStep =
    if ieq(node, ~1) then
        @{status = PositionReady(), node = node, depth = depth}
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => @{status = PositionReference(), node = node, depth = depth}
        | @{found = true, at = at} =>
            case+ glyph_position_graph_visit(g, at) of
            | PositionResolved() => @{status = PositionReady(), node = node, depth = depth}
            | PositionVisiting() => @{status = PositionReference(), node = node, depth = depth}
            | PositionFresh() =>
                if left = 0 then
                    @{status = PositionReference(), node = node, depth = depth}
                else let
                    val () = glyph_position_graph_push(g, depth, at)
                    val () = glyph_position_graph_set_visit(g, at, PositionVisiting())
                    val p = glyph_position_cache_get(c, at)
                in
                    descend(
                        left - 1,
                        s,
                        meta,
                        c,
                        g,
                        mode,
                        glyph_position_graph_parent(mode, p),
                        depth + 1
                    )
                end

fun finish{n:nat}(
    g: !GlyphPositionGraph(n),
    c: !GlyphPositionCache(n),
    node: GlyphNode(n),
    change: GlyphPositionChange
): GlyphPositionStatus =
    if not(glyph_position_ready(change.status)) then
        change.status
    else let
        val () = glyph_position_cache_set(c, node, change.value)
        val () = glyph_position_graph_set_visit(g, node, PositionResolved())
    in
        PositionReady()
    end

fun settle{n:nat}(
    g: !GlyphPositionGraph(n),
    c: !GlyphPositionCache(n),
    mode: GlyphPositionGraphMode,
    node: GlyphNode(n)
): GlyphPositionStatus = let
    val p = glyph_position_cache_get(c, node)
    val parent = glyph_position_graph_parent(mode, p)
in
    if ieq(parent, ~1) then
        finish(g, c, node, glyph_position_graph_change(g, mode, node, p, glyph_position_empty()))
    else
        case+ glyph_position_graph_node(g, parent) of
        | @{found = false, at = _} => PositionReference()
        | @{found = true, at = base} => finish(
                g,
                c,
                node,
                glyph_position_graph_change(g, mode, node, p, glyph_position_cache_get(c, base))
            )
end

fun unwind{n,k:nat | k <= n} .<k>. (
    depth: int(k),
    g: !GlyphPositionGraph(n),
    c: !GlyphPositionCache(n),
    mode: GlyphPositionGraphMode
): GlyphPositionStatus =
    if depth = 0 then
        PositionReady()
    else let
        val node = glyph_position_graph_path(g, depth - 1)
    in
        if node < 0 then
            PositionReference()
        else let
            val status = settle(g, c, mode, node)
        in
            if glyph_position_ready(status) then
                unwind(depth - 1, g, c, mode)
            else
                status
        end
    end

fun unwind_from{n:nat}(
    depth: GlyphPathDepth,
    g: !GlyphPositionGraph(n),
    c: !GlyphPositionCache(n),
    mode: GlyphPositionGraphMode,
    count: int(n)
): GlyphPositionStatus =
    if depth <= count then
        unwind(depth, g, c, mode)
    else
        PositionReference()

implement glyph_position_graph_chain{n}(s, meta, c, g, mode, node) = let
    val live = meta.live
    and count = glyph_storage_count(s)
in
    if live <= count then let
        val path = descend(live, s, meta, c, g, mode, node, 0)
    in
        if glyph_position_ready(path.status) then
            unwind_from(path.depth, g, c, mode, count)
        else
            path.status
    end else
        PositionReference()
end
