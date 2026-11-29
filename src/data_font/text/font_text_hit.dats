#include "data_font/private/font_text_internal.hats"
staload "data_font/resources/font_hit.sats"
staload "data_font/text/span/font_span_hit.sats"
staload "data_font/text/font_text_hit.sats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_text/utf8/utf8.sats"

fun snap{n,m,i:nat | i + m <= n} .<m>. (
    left: int(m),
    a: !NativeTextAnalysisOf(n),
    source: int,
    length: int,
    i: int(i)
): int =
    if left = 0 then
        length
    else let
        val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
        val start = scalar_start_at(text, i)
    in
        if native_text_analysis_grapheme_at(a, i) andalso ige(start, source) then
            start
        else
            snap(left - 1, a, source, length, i + 1)
    end

fun click_offset{n:nat}(layout: !FontSpanLayoutOf(n), source: int, length: int): int = let
    val+ FontSpanLayout(a, items, runs, parts, order, n, width, direction) = layout
in
    snap(native_text_analysis_count(a), a, source, length, 0)
end

fun rounded(value: int): int =
    iadd(
        idiv(value, 64),
        if ige(imod(value, 64), 32) then
            1
        else if ile(imod(value, 64), ~32) then
            ~1
        else
            0
    )

fun bounded{n:nat}(layout: !FontSpanLayoutOf(n), query: TextQuery, length: int): TextQuery =
    @{
        caret = query.caret,
        value = imin(
            if query.caret then
                length
            else
                font_span_width(layout),
            (* clamp: the query offset is clipped to the text window [0, length] (or the layout width) *)
            imax(0, query.value)
        )
    }

(* The hit offsets and widths come from non-negative layout rows, so the logged branch is a defensive fallback only. *)
fun hit_nat(value: int): [h:nat] int(h) = let
    val v = airlock_int(value)
in
    if v >= 0 then
        v
    else let
        val () = println!("event=font_span_text_hit status=rejected reason=negative_hit")
    in
        0
    end
end

implement font_span_text_hit(layout, query, length) = let
    val raw = font_span_hit(layout, bounded(layout, query, length))
in
    if query.caret then
        hit_nat(rounded(raw))
    else
        (* clamp: the hit offset is clipped to the text window [0, length] *)
        hit_nat(click_offset(layout, imin(length, imax(0, raw)), length))
end

fun queried{b:bool}(slot: !option_vt(FontTextCache, b), n: int, query: TextQuery): FontTextResult =
    case+ slot of
    | None_vt() => font_text_layout_error(SpanShaping())
    | Some_vt(cache) => let
            val+ FontTextCache(key, layout, px, tail) = cache
            val value = font_span_text_hit(layout, query, n)
        in
            font_text_valued(value)
        end

fun active(
    f: !Font,
    session: &FontTextSession >> FontTextSession,
    b: !Buf,
    n: int,
    query: TextQuery
): FontTextResult = let
    val+ @FontTextSession(assets, held, p, a, m, spare) = session
    var cache: Option_vt(FontTextCache) = held
    val px = font_get_px(f)
    val options: FontSpanOptions = @{primary = p, fallback = a, scale = @{xPpem = px, yPpem = px}}
    val result = (
        case+ font_text_cache_prepare(cache, f, assets, b, n, options) of
        | ~Some_vt(e) => font_text_layout_error(e)
        | ~None_vt() => queried(cache, n, query)
    ): FontTextResult
    val () = held := cache
    prval () = fold@(session)
in
    result
end

fun dispatch{b:bool}(
    state: &option_vt(FontTextSession, b) >> option_vt(FontTextSession, b),
    f: !Font,
    source: !Buf,
    n: int,
    query: TextQuery
): FontTextResult =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            font_text_unready()
        end
    | @Some_vt(session) => let
            val result = active(f, session, source, n, query)
            prval () = fold@(state)
        in
            result
        end

implement font_text_hit(f, b, n, query) = let
    var state = font_text_take(f)
    val result = dispatch(state, f, b, n, query)
    val () = font_text_put(f, state)
in
    result
end
