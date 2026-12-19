#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_graph_types.sats"
staload "data_font/glyph/position/glyph_position_graph.sats"
staload "data_font/glyph/position/glyph_position_graph_work.sats"

implement glyph_position_graph_parent(mode, p) =
    case+ p.attachment of
    | AttachmentNone() => ~1
    | AttachmentCursive() => p.parent
    | AttachmentMark() => if mode.final then p.parent else ~1

(* The distance of two pen positions: at most twice a pen's bound either way, below 2^62. *)
typedef OriginDistance =
    [t:int | ~(2 * GLYPH_WALK_SUM(0)) <= t; t <= 2 * GLYPH_WALK_SUM(0)] llint(t)

fn origin_delta(
    d: GlyphPositionDirection,
    own: GlyphPositionOrigin,
    base: GlyphPositionOrigin
):<> @{x = OriginDistance, y = OriginDistance} =
    case+ d of
    | PositionLTR() => @{x = llint_sub(base.x, own.x), y = llint_sub(base.y, own.y)}
    | PositionRTL() => @{x = llint_sub(own.x, base.x), y = llint_sub(own.y, base.y)}

fn marked{n:nat}(
    g: !GlyphPositionGraph(n),
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    base: GlyphNode(n),
    p: GlyphPosition,
    parent: GlyphPosition
):<1> GlyphPositionChange = let
    val own = glyph_position_graph_origin(g, node)
    and at = glyph_position_graph_origin(g, base)
    val delta = origin_delta(d, own, at)
    val xa: GlyphCoordinate = @{status = PositionReady(), value = p.xAdvance}
    val ya: GlyphCoordinate = @{status = PositionReady(), value = p.yAdvance}
    val x = glyph_position_checked(llint_add(
        llint_add(llint_of_any_int(p.xOffset), llint_of_any_int(parent.xOffset)),
        delta.x
    ))
    val y = glyph_position_checked(llint_add(llint_of_any_int(p.yOffset), delta.y))
in
    glyph_position_change(xa, ya, x, y, p)
end

fn mark{n:nat}(
    g: !GlyphPositionGraph(n),
    d: GlyphPositionDirection,
    node: GlyphNode(n),
    p: GlyphPosition,
    parent: GlyphPosition
):<1> GlyphPositionChange =
    case+ glyph_position_graph_node(g, p.parent) of
    | @{found = false, at = _} => @{status = PositionReference(), value = p}
    | @{found = true, at = base} => marked(g, d, node, base, p, parent)

implement glyph_position_graph_change(g, mode, node, p, parent) =
    case+ p.attachment of
    | AttachmentNone() => @{status = PositionReady(), value = p}
    | AttachmentCursive() => glyph_position_change(
            @{status = PositionReady(), value = p.xAdvance},
            @{status = PositionReady(), value = p.yAdvance},
            @{status = PositionReady(), value = p.xOffset},
            glyph_position_sum(p.yOffset, parent.yOffset),
            p
        )
    | AttachmentMark() =>
        if mode.final then
            mark(g, mode.direction, node, p, parent)
        else
            @{status = PositionReady(), value = p}
