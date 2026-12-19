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
staload "data_font/glyph/position/glyph_position_graph_work.sats"

(* Each descent step claims the path slot numbered by the steps already taken, start - left. It is below n:
   at least one step is left and start <= n. *)
fun descend{n,start,r:nat | r <= start; start <= n} .<r>. (
    start: int(start),
    left: int(r),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    c: !GlyphPositionCache(n),
    g: !GlyphPositionGraph(n),
    mode: GlyphPositionGraphMode,
    node: GlyphLinkId
):<1> GlyphPositionPathStep(n) =
    if node < 0 then
        @{status = PositionReady(), depth = start - left}
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => @{status = PositionReference(), depth = start - left}
        | @{found = true, at = at} =>
            case+ glyph_position_graph_visit(g, at) of
            | PositionResolved() => @{status = PositionReady(), depth = start - left}
            | PositionVisiting() => @{status = PositionReference(), depth = start - left}
            | PositionFresh() =>
                if left = 0 then
                    @{status = PositionReference(), depth = start - left}
                else let
                    val () = glyph_position_graph_push(g, start - left, at)
                    val () = glyph_position_graph_set_visit(g, at, PositionVisiting())
                    val p = glyph_position_cache_get(c, at)
                in
                    descend(
                        start,
                        left - 1,
                        s,
                        meta,
                        c,
                        g,
                        mode,
                        glyph_position_graph_parent(mode, p)
                    )
                end

fn finish{n:nat}(
    g: !GlyphPositionGraph(n),
    c: !GlyphPositionCache(n),
    node: GlyphNode(n),
    change: GlyphPositionChange
):<!wrt> GlyphPositionStatus =
    if not(glyph_position_ready(change.status)) then
        change.status
    else let
        val () = glyph_position_cache_set(c, node, change.value)
        val () = glyph_position_graph_set_visit(g, node, PositionResolved())
    in
        PositionReady()
    end

fn settle{n:nat}(
    g: !GlyphPositionGraph(n),
    c: !GlyphPositionCache(n),
    mode: GlyphPositionGraphMode,
    node: GlyphNode(n)
):<1> GlyphPositionStatus = let
    val p = glyph_position_cache_get(c, node)
    val parent = glyph_position_graph_parent(mode, p)
in
    if parent < 0 then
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
):<1> GlyphPositionStatus =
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

implement glyph_position_graph_chain{n}(s, meta, c, g, mode, node) = let
    val live = meta.live
    and count = glyph_storage_count(s)
in
    if live <= count then let
        val path = descend(live, live, s, meta, c, g, mode, node)
    in
        if glyph_position_ready(path.status) then
            unwind(path.depth, g, c, mode)
        else
            path.status
    end else
        PositionReference()
end
