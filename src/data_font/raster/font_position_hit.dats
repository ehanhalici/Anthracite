#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font_hit.sats"
staload "data_font/raster/font_position.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/private/font_run_work.sats"

implement font_hit_edge(query, source, x, best) = let
    val distance = iabs(isub(query.value, if query.caret then source else x))
    val value = if query.caret then x else source
in
    if ilt(distance, best.distance) then
        @{distance = distance, value = value}
    else
        best
end

fun edges(
    v: GlyphView,
    d: GlyphPositionDirection,
    offset: int,
    origin: FontRunPen,
    query: TextQuery,
    best: TextHit
): TextHit =
    if ile(v.position.xAdvance, 0) then
        best
    else let
        val left = iadd(offset, origin.x)
        val right = iadd(left, v.position.xAdvance)
        val start =
            case+ d of
            | PositionLTR() => left
            | PositionRTL() => right
        val finish =
            case+ d of
            | PositionLTR() => right
            | PositionRTL() => left
        val first = font_hit_edge(query, v.core.sourceStart, start, best)
    in
        font_hit_edge(query, v.core.sourceEnd, finish, first)
    end

fun walk{n:nat} .<n>. (
    left: int(n),
    p: !GlyphPositioned(1),
    offset: int,
    query: TextQuery,
    node: int,
    pen: FontRunPen,
    best: TextHit
): TextHit =
    if left = 0 then
        best
    else let
        val v = glyph_position_query(p, node)
        val d = glyph_position_direction(p)
        val next = edges(v, d, offset, font_run_origin(d, pen, v.position), query, best)
    in
        walk(left - 1, p, offset, query, v.links.next, font_run_next(d, pen, v.position), next)
    end

implement font_position_hit(p, offset, query, best) = let
    val meta = glyph_position_meta(p)
    val extent = font_run_measure(p)
    (* The live count comes from the run meta; a negative one is rejected visibly, never walked as 0. *)
    val live = meta.live
in
    walk(
        live,
        p,
        offset,
        query,
        meta.head,
        font_run_initial(glyph_position_direction(p), extent),
        best
    )
end
