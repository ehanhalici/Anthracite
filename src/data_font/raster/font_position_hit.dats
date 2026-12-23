#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font_hit.sats"
staload "data_font/raster/font_position.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/text/run/font_run.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/private/font_run_work.sats"
#include "data_font/raster/font_run_fold.hats"
#include "foundation/saturating.hats"

(* clamp: an edge that hangs over the start of the line puts the caret at the start. *)
fn caret_at{x:int}(x: int(x)):<> Nat = if x > 0 then x else 0

implement font_hit_edge(query, source, x, best) = let
    val gap = llint_sub(
        llint_of_any_int(query.value),
        llint_of_any_int(if query.caret then source else x)
    )
    val distance = if gap < 0LL then llint_sub(0LL, gap) else gap
    val value: Nat = if query.caret then caret_at(x) else source
in
    if distance < best.distance then
        @{distance = distance, value = value}
    else
        best
end

fn edges(
    v: GlyphView,
    d: GlyphPositionDirection,
    offset: FontSpanAdvance,
    origin: FontRunPen,
    query: TextQuery,
    best: TextHit
):<1> TextHit =
    if v.position.xAdvance <= 0 then
        best
    else let
        val left = saturating_sum(offset, origin.x)
        val right = saturating_sum(left, v.position.xAdvance)
        val start = (
            case+ d of
            | PositionLTR() => left
            | PositionRTL() => right
        ): I32
        val finish = (
            case+ d of
            | PositionLTR() => right
            | PositionRTL() => left
        ): I32
        val first = font_hit_edge(query, v.core.sourceStart, start, best)
    in
        font_hit_edge(query, v.core.sourceEnd, finish, first)
    end

typedef Hit = @{
    offset = FontSpanAdvance,
    query = TextQuery
}

implement font_run_fold$step<TextHit,FontRunNone,FontRunNone,Hit> (f, r, e, d, v, origin, best) =
    edges(v, d, e.offset, origin, e.query, best)

implement font_position_hit(p, offset, query, best) = let
    var e: Hit = @{offset = offset, query = query}
    var none = FontRunNone()
in
    font_run_fold<TextHit,FontRunNone,FontRunNone,Hit>(p, none, none, e, font_run_measure(p), best)
end
