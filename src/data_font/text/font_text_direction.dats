#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"

fun resolved{b:bool}(slot: !option_vt(FontTextCache, b)): FontTextResultOf(1) =
    case+ slot of
    | None_vt() => font_text_layout_error(SpanShaping())
    | Some_vt(cache) => let
            val+ FontTextCache(key, layout, px, tail) = cache
        in
            font_text_valued(font_span_direction(layout))
        end

fun active(
    f: !Font,
    session: &FontTextSession >> FontTextSession,
    b: !Buf,
    length: int
): FontTextResultOf(1) = let
    val+ @FontTextSession(assets, held, primary, fallback, metrics, spare) = session
    var cache: Option_vt(FontTextCache) = held
    val px = font_get_px(f)
    val options: FontSpanOptions = @{
        primary = primary,
        fallback = fallback,
        scale = @{xPpem = px, yPpem = px}
    }
    val prepared = font_text_cache_prepare(cache, f, assets, b, length, options)
    val result = (
        case+ prepared of
        | ~Some_vt(error) => font_text_layout_error(error)
        | ~None_vt() => resolved(cache)
    ): FontTextResultOf(1)
    val () = held := cache
    prval () = fold@(session)
in
    result
end

fun direction(
    f: !Font,
    state: &Option_vt(FontTextSession) >> _,
    b: !Buf,
    length: int
): FontTextResultOf(1) =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            font_text_unready()
        end
    | @Some_vt(session) => let
            val result = active(f, session, b, length)
            prval () = fold@(state)
        in
            result
        end

implement font_text_direction_code(f, b, length) = let
    var state = font_text_take(f)
    val result = direction(f, state, b, length)
    val () = font_text_put(f, state)
in
    result
end
