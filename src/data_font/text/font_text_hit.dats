#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font_hit.sats"
staload "data_font/text/span/font_span_hit.sats"
staload "data_font/text/font_text_hit.sats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_text/utf8/utf8.sats"

(* left counts the scalars still to visit; the scalar at hand is total - left, so no index is incremented. *)
fun snap{n,m:nat | m <= n} .<m>. (
    left: int(m),
    a: !NativeTextAnalysisOf(n),
    source: Nat,
    length: Sz,
    total: int(n)
):<1> Sz =
    if left = 0 then
        length
    else let
        val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
        val i = total - left
        val start = scalar_start_at(text, i)
    in
        if native_text_analysis_grapheme_at(a, i) andalso start >= source then
            start
        else
            snap(left - 1, a, source, length, total)
    end

fn click_offset{n:nat}(layout: !FontSpanLayoutOf(n), source: Nat, length: Sz):<1> Sz = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
    val count = native_text_analysis_count(a)
in
    snap(count, a, source, length, count)
end

(* A caret position in pixels: the 26.6 value rounded to the nearest pixel, a half going up. *)
fn rounded{o:nat | o <= I32_MAX}(value: int(o)):<> Sz = let
    val whole = value / 64
in
    if value % 64 >= 32 then whole + 1 else whole
end

fn bounded{n:nat}(layout: !FontSpanLayoutOf(n), query: TextQuery, length: Sz):<> TextQuery =
    @{
        caret = query.caret,
        value = min(
            (
                if query.caret then
                    length
                else
                    font_span_width(layout)
            ): Nat,
            (* clamp: the query offset is clipped to the text's length (or the layout width) *)
            query.value
        )
    }

implement font_span_text_hit(layout, query, length) = let
    val raw = font_span_hit(layout, bounded(layout, query, length))
in
    if query.caret then
        (* clamp: no int is past this end; the type of a natural number leaves it out *)
        rounded(min(raw, 2147483647))
    else
        (* clamp: the hit offset is clipped to the text's length *)
        click_offset(layout, min(length, raw), length)
end
