#include "data_font/native/text/native_text_items_internal.hats"

typedef SourceEnvelope = @{
    start = int,
    finish = int
}

fun envelope{c,k,i:nat | i + k <= c} .<k>. (
    left: int(k),
    text: !ScalarTextOf(c),
    index: int(i),
    span: SourceEnvelope
): SourceEnvelope =
    if left = 0 then
        span
    else let
        val first = scalar_start_at(text, index)
        and last = scalar_end_at(text, index)
        val next: SourceEnvelope = @{
            start = imin(span.start, first),
            finish = imax(span.finish, last)
        }
    in
        envelope(left - 1, text, index + 1, next)
    end

(* The range must start at a scalar and end inside the text; @(false, _) otherwise (the item is not read). *)
fun item_of{c,s,f:nat | s < c; s <= f; f <= c}(
    a: !NativeTextAnalysisOf(c),
    text: !ScalarTextOf(c),
    start: int(s),
    finish: int(f)
): NativeTextItem = let
    val span = envelope(
        finish - start,
        text,
        start,
        @{start = scalar_start_at(text, start), finish = scalar_end_at(text, start)}
    )
in
    @{
        start = start,
        finish = finish,
        sourceStart = span.start,
        sourceEnd = span.finish,
        level = native_text_analysis_level(a, start),
        script = native_text_analysis_script(a, start)
    }
end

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
        @(true, item_of(a, text, s, f))
end

implement native_text_item_direction(item) =
    if ieq(imod(item.level, 2), 0) then
        ShapeLTR()
    else
        ShapeRTL()
