#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font_hit.sats"
staload "data_font/text/span/font_span_hit.sats"
staload "data_font/text/font_text_hit.sats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_text/utf8/utf8.sats"

(* left counts the scalars still to visit; the scalar at hand is total - left, so no index is incremented. *)
fun snap{n,m:nat | m <= n}{l:int} .<m>. (
    left: int(m),
    a: !NativeTextAnalysisOf(n),
    source: int,
    length: int(l),
    total: int(n)
):<1> [h:int | h == l || h >= 0] int(h) =
    if left = 0 then
        length
    else let
        val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
        val i = total - left
        val start = scalar_start_at(text, i)
    in
        if native_text_analysis_grapheme_at(a, i) andalso ige(start, source) then
            start
        else
            snap(left - 1, a, source, length, total)
    end

fn click_offset{n:nat}{l:int}(
    layout: !FontSpanLayoutOf(n),
    source: int,
    length: int(l)
):<1> [h:int | h == l || h >= 0] int(h) = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
    val count = native_text_analysis_count(a)
in
    snap(count, a, source, length, count)
end

(* A caret position in pixels: the 26.6 value rounded to the nearest pixel, a half going up. The value is a natural
   (a layout row's position), so it is a whole number of 64ths plus a remainder below 64; one more than the whole
   part is written as the value minus what is left of it (a subtraction of naturals), which fits whatever the value. *)
fn rounded{o:nat}(value: int(o)):<> [h:nat] int(h) = let
    val whole = value / 64
    val rest = value % 64
in
    if rest >= 32 then
        value - ((value - whole) - 1)
    else
        whole
end

fn bounded{n:nat}(layout: !FontSpanLayoutOf(n), query: TextQuery, length: int):<> TextQuery =
    @{
        caret = query.caret,
        value = min(
            if query.caret then
                length
            else
                font_span_width(layout),
            (* clamp: the query offset is clipped to the text window [0, length] (or the layout width) *)
            max(0, query.value)
        )
    }

fn hit_rejected(reason: string):<1> [h:nat | h <= SZ_MAX] int(h) = let
    val () = println!("event=font_span_text_hit status=rejected reason=", reason)
in
    0
end

(* The hit offsets and widths come from layout rows, so the logged branches are a defensive fallback only. *)
fn hit_size{v:int}(v: int(v)):<1> [h:nat | h <= SZ_MAX] int(h) =
    if v < 0 then
        hit_rejected("negative_hit")
    else if v <= SZ_MAX_VALUE then
        v
    else
        hit_rejected("hit_past_sizes")

(* The caller's plain length is read once as a 32-bit int. *)
implement font_span_text_hit(layout, query, length0) = let
    val length = int_of_llint(llint_of_any_int(length0))
    val raw = font_span_hit(layout, bounded(layout, query, length))
in
    if query.caret then
        hit_size(rounded(raw))
    else
        (* clamp: the hit offset is clipped to the text window [0, length] *)
        hit_size(click_offset(layout, min(length, max(0, raw)), length))
end
