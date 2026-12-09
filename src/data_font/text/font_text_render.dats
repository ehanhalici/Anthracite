#include "data_font/private/font_text_internal.hats"
#include "data_font/text/font_text_pixels.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/private/font_text_dispatch.sats"

fun raster_status_code(s: FontRunStatus): int =
    case+ s of
    | FontRunReady() => 0
    | FontRunFace() => 1
    | FontRunScale() => 2
    | FontRunOverflow() => 3
    | FontRunRaster() => 4
    | FontRunGraph() => 5

fun status{w:nat | w <= SPAN_PX_MAX}(s: FontRunStatus, width: int(w)): FontTextPixels = let
    val code = raster_status_code(s)
    val () =
        if ine(code, 0) then
            println!("event=native_span_raster reason_code=", code)
        else
            ()
in
    case+ s of
    | FontRunReady() => font_text_valued(width)
    | FontRunFace() => font_text_layout_error(SpanShaping())
    | FontRunScale() => font_text_layout_error(SpanShaping())
    | FontRunOverflow() => font_text_layout_error(SpanOverflow())
    | FontRunRaster() => font_text_layout_error(SpanShaping())
    | FontRunGraph() => font_text_layout_error(SpanShaping())
end

fun rendered{b:bool}(
    f: !Font,
    r: !Rend,
    slot: !option_vt(FontTextCache, b),
    x: double,
    y: double,
    color: uint
): FontTextPixels =
    case+ slot of
    | None_vt() => font_text_layout_error(SpanShaping())
    | Some_vt(cache) => let
            val+ FontTextCache(key, layout, px, tail) = cache
            val outcome = font_span_draw(f, r, layout, x, y, color)
        in
            status(outcome, pixels(font_span_width(layout)))
        end

fun drawn_with(
    f: !Font,
    r: !Rend,
    assets: !NativeTextAssets,
    held: &Option_vt(FontTextCache) >> _,
    primary: int,
    fallback: int,
    b: !Buf,
    length: int,
    x: double,
    y: double,
    color: uint
): FontTextPixels = let
    val px = font_get_px(f)
    var cache: Option_vt(FontTextCache) = held
    val options: FontSpanOptions = @{
        primary = primary,
        fallback = fallback,
        scale = @{xPpem = px, yPpem = px}
    }
    val prepared = font_text_cache_prepare(cache, f, assets, b, length, options)
    val result = (
        case+ prepared of
        | ~Some_vt(error) => font_text_layout_error(error)
        | ~None_vt() => rendered(f, r, cache, x, y, color)
    ): FontTextPixels
    val () = held := cache
in
    result
end

fun active(
    f: !Font,
    r: !Rend,
    session: &FontTextSession >> FontTextSession,
    b: !Buf,
    length: int,
    x: double,
    y: double,
    color: uint
): FontTextPixels = let
    val+ @FontTextSession(assets, held, primary, fallback, metrics, spare) = session
    val result = drawn_with(f, r, assets, held, primary, fallback, b, length, x, y, color)
    prval () = fold@(session)
in
    result
end

(* Raw text is copied into the session's spare buffer (no buffer per call). *)
fun raw_active{n:nat}(
    f: !Font,
    r: !Rend,
    session: &FontTextSession >> FontTextSession,
    p: ptr,
    length: int(n),
    x: double,
    y: double,
    color: uint
): FontTextPixels = let
    val+ @FontTextSession(assets, held, primary, fallback, metrics, spare) = session
    val () = buf_clear(spare)
    val () = buf_append(spare, p, length)
    val result = drawn_with(f, r, assets, held, primary, fallback, spare, length, x, y, color)
    prval () = fold@(session)
in
    result
end

fun raw_draw{n:nat}(
    f: !Font,
    r: !Rend,
    state: &Option_vt(FontTextSession) >> _,
    p: ptr,
    length: int(n),
    x: double,
    y: double,
    color: uint
): FontTextPixels =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            font_text_unready()
        end
    | @Some_vt(session) => let
            val result = raw_active(f, r, session, p, length, x, y, color)
            prval () = fold@(state)
        in
            result
        end

implement font_text_draw_raw(f, r, p, length, x, y, color) = let
    var state = font_text_take(f)
    val result = raw_draw(f, r, state, p, length, n_i2d(x), n_i2d(y) + n_i2d(font_asc(f)), color)
    val () = font_text_put(f, state)
in
    result
end

fun session_draw(
    f: !Font,
    r: !Rend,
    state: &Option_vt(FontTextSession) >> _,
    b: !Buf,
    length: int,
    x: double,
    y: double,
    color: uint
): FontTextPixels =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            font_text_unready()
        end
    | @Some_vt(session) => let
            val result = active(f, r, session, b, length, x, y, color)
            prval () = fold@(state)
        in
            result
        end

implement font_text_draw_baseline(f, r, b, length, x, y, color) = let
    var state = font_text_take(f)
    val result = session_draw(f, r, state, b, length, x, y, color)
    val () = font_text_put(f, state)
in
    result
end

implement font_text_draw(f, r, b, length, x, y, color) =
    font_text_draw_baseline(f, r, b, length, n_i2d(x), n_i2d(y) + n_i2d(font_asc(f)), color)
