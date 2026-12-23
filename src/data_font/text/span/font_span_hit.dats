#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font.sats"
staload "foundation/work_tally.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/text/span/font_span_hit.sats"
staload "data_font/raster/font_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
#include "data_font/text/span/font_span_fold.hats"
#include "foundation/checked_ix.hats"
#include "foundation/saturating.hats"

(* The value of a hit is a pixel or a source byte, any int: read once against 0 <= x; a negative one is
   reported on f and read as 0. *)
fn hit_value(f: !Font, hit: TextHit):<1> [r:nat | r <= I32_MAX] int(r) = let
    val i = int_word(hit.value)
in
    if i >= 0 then
        i
    else let
        val () = font_report(f, ReportFont(ReportNegativeHit(i)))
    in
        0
    end
end

fn queried{b:bool}(
    slot: !option_vt(FontNativeRun, b),
    offset: FontSpanAdvance,
    query: TextQuery,
    best: TextHit
):<1> TextHit =
    case+ slot of
    | None_vt() => best
    | Some_vt(run) => let
            val+ FontNativeRun(p, token) = run
        in
            font_position_hit(p, offset, query, best)
        end

fn text{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    i: int(i),
    offset: FontSpanAdvance,
    query: TextQuery,
    best: TextHit
):<1> TextHit = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(i))
    val result = queried(!cell, offset, query, best)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    result
end

fn placed{n,i:nat | i < n}(
    runs: !FontSpanRunsOf(n),
    i: int(i),
    p: FontSpanPart,
    query: TextQuery,
    best: TextHit
):<1> TextHit =
    case+ p.kind of
    | SpanTextPart() => text(runs, i, p.x, query, best)
    | SpanTabPart() => font_hit_edge(
            query,
            p.sourceEnd,
            saturating_sum(p.x, p.width),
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

implement font_span_hit(f, layout, query) = let
    var none = FontSpanNone()
    var q: Probe = query
    val result = font_span_fold<TextHit,FontSpanNone,FontSpanNone,Probe>(
        none,
        none,
        q,
        layout,
        @{distance = 2147483647LL, value = 0}
    )
in
    hit_value(f, result)
end
