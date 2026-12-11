#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font_hit.sats"
staload "data_font/text/span/font_span_hit.sats"
staload "data_font/raster/font_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
#include "data_font/text/span/font_span_fold.hats"
#include "foundation/checked_ix.hats"

fun queried{b:bool}(
    slot: !option_vt(FontNativeRun, b),
    offset: int,
    query: TextQuery,
    best: TextHit
): TextHit =
    case+ slot of
    | None_vt() => best
    | Some_vt(run) => let
            val+ FontNativeRun(p, token) = run
        in
            font_position_hit(p, offset, query, best)
        end

fun text{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    i: int(i),
    offset: int,
    query: TextQuery,
    best: TextHit
): TextHit = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(i))
    val result = queried(!cell, offset, query, best)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    result
end

fun placed{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    i: int(i),
    p: FontSpanPart,
    query: TextQuery,
    best: TextHit
): TextHit =
    case+ p.kind of
    | SpanTextPart() => text(runs, i, p.x, query, best)
    | SpanTabPart() => font_hit_edge(
            query,
            p.sourceEnd,
            iadd(p.x, p.width),
            font_hit_edge(query, p.sourceStart, p.x, best)
        )
    | SpanLineEndPart() => best
    | SpanSkipPart() => best

(* The walk's plain value: the query every part is asked. *)
typedef Probe = TextQuery

implement font_span_fold$step<TextHit,FontSpanNone,FontSpanNone,Probe> (
    fe,
    re,
    query,
    runs,
    row,
    p,
    best
) = placed(runs, row, p, query, best)

implement font_span_fold$bad<TextHit> (best) = best

implement font_span_hit(layout, query) = let
    var none = FontSpanNone()
    var q: Probe = query
    val result = font_span_fold<TextHit,FontSpanNone,FontSpanNone,Probe>(
        none,
        none,
        q,
        layout,
        @{distance = SIGNED_INT_MAX_VALUE, value = 0}
    )
in
    checked_nat("font_span_hit", result.value)
end
