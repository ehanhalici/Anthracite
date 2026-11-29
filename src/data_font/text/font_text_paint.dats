#include "data_font/private/font_text_internal.hats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/span/font_span_paint.sats"
staload "data_font/text/font_text_paint.sats"
staload "data_font/resources/font_document_metrics.sats"

fun pixels(value: int): int = iadd(idiv(value, 64), if ieq(imod(value, 64), 0) then 0 else 1)

fun painted{b:bool}(
    slot: !option_vt(FontTextCache, b),
    f: !Font,
    r: !Rend,
    paint: TextPaint,
    x: int,
    y: int,
    c: uint
): FontTextResult =
    case+ slot of
    | None_vt() => font_text_layout_error(SpanShaping())
    | Some_vt(cache) => let
            val+ FontTextCache(key, layout, px, tail) = cache
            val metrics = font_document_metrics(f)
            val baseline =
                if paint.selection then
                    y
                else
                    iadd(y, metrics.ascent)
            val status = font_span_paint(f, r, layout, paint, n_i2d(x), n_i2d(baseline), c)
        in
            case+ status of
            | FontRunReady() => font_text_valued(pixels(font_span_width(layout)))
            | FontRunFace() => font_text_layout_error(SpanShaping())
            | FontRunScale() => font_text_layout_error(SpanShaping())
            | FontRunOverflow() => font_text_layout_error(SpanOverflow())
            | FontRunRaster() => font_text_layout_error(SpanShaping())
            | FontRunGraph() => font_text_layout_error(SpanShaping())
        end

fun active(
    f: !Font,
    r: !Rend,
    session: &FontTextSession >> FontTextSession,
    b: !Buf,
    n: int,
    paint: TextPaint,
    x: int,
    y: int,
    c: uint
): FontTextResult = let
    val+ @FontTextSession(assets, held, p, a, m, spare) = session
    var cache: Option_vt(FontTextCache) = held
    val px = font_get_px(f)
    val options: FontSpanOptions = @{primary = p, fallback = a, scale = @{xPpem = px, yPpem = px}}
    val result = (
        case+ font_text_cache_prepare(cache, f, assets, b, n, options) of
        | ~Some_vt(e) => font_text_layout_error(e)
        | ~None_vt() => painted(cache, f, r, paint, x, y, c)
    ): FontTextResult
    val () = held := cache
    prval () = fold@(session)
in
    result
end

fun dispatch{b:bool}(
    state: &option_vt(FontTextSession, b) >> option_vt(FontTextSession, b),
    f: !Font,
    r: !Rend,
    source: !Buf,
    n: int,
    paint: TextPaint,
    x: int,
    y: int,
    c: uint
): FontTextResult =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            font_text_unready()
        end
    | @Some_vt(session) => let
            val result = active(f, r, session, source, n, paint, x, y, c)
            prval () = fold@(state)
        in
            result
        end

implement font_text_paint(f, r, b, n, paint, x, y, c) = let
    var state = font_text_take(f)
    val result = dispatch(state, f, r, b, n, paint, x, y, c)
    val () = font_text_put(f, state)
in
    result
end
