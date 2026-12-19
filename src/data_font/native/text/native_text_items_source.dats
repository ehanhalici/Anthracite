#include "data_font/native/text/native_text_items_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

typedef SourceEnvelope = @{
    start = int,
    finish = int
}

(* left scalars remain below last: the scalar folded in is last - left, so the walk covers [last - left, last). *)
fun envelope{c,f,k:nat | k <= f; f <= c} .<k>. (
    left: int(k),
    text: !ScalarTextOf(c),
    last: int(f),
    span: SourceEnvelope
):<1> SourceEnvelope =
    if left = 0 then
        span
    else let
        val index = last - left
        val first = scalar_start_at(text, index)
        and stop = scalar_end_at(text, index)
        val next: SourceEnvelope = @{
            start = min(span.start, first),
            finish = max(span.finish, stop)
        }
    in
        envelope(left - 1, text, last, next)
    end

(* The range starts at a scalar and ends inside the text. *)
fn item_of{c,s,f:nat | s < c; s <= f; f <= c}(
    a: !NativeTextAnalysisOf(c),
    text: !ScalarTextOf(c),
    start: int(s),
    finish: int(f)
):<1> NativeTextItem = let
    val span = envelope(
        finish - start,
        text,
        finish,
        @{start = scalar_start_at(text, start), finish = scalar_end_at(text, start)}
    )
in
    @{
        start = start,
        finish = finish,
        sourceStart = span.start,
        sourceEnd = span.finish,
        level = native_text_analysis_level(a, start),
        script = native_text_analysis_script_at(a, start)
    }
end

implement native_text_item_read_at(a, start, finish) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
in
    item_of(a, text, start, finish)
end

(* The gate of the plain range: it must start at a scalar and end inside the text; @(false, _) otherwise (the item
   is not read). *)
implement native_text_item_read(a, start, finish) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val s = airlock_int(start)
    val f = airlock_int(finish)
    val count = scalar_count(text)
    val none: NativeTextItem = @{
        start = 0,
        finish = 0,
        sourceStart = 0,
        sourceEnd = 0,
        level = 0,
        script = @{code = SCRIPT_UNKNOWN}
    }
in
    if s < 0 then
        @(false, none)
    else if s >= count then
        @(false, none)
    else if f < s then
        @(false, none)
    else if f > count then
        @(false, none)
    else
        @(true, native_text_item_read_at(a, s, f))
end

(* The item level is a plain int field: an even level reads left to right, and the low bit is the parity of every
   int (the same answer as the remainder by 2, which is 0 exactly for even levels). *)
implement native_text_item_direction(item) =
    if ieq(anth_iand(item.level, 1), 0) then
        ShapeLTR()
    else
        ShapeRTL()
