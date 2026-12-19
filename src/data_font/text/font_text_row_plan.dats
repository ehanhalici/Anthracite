#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"

fn selected_plan{l:nat}(
    hit: Option_vt(FontTextCache),
    f: !Font,
    assets: !NativeTextAssets,
    source: !Buf,
    length: int(l),
    options: FontSpanOptions
):<1> FontSpanRead =
    case+ hit of
    | ~None_vt() => font_span_make(f, assets, source, length, options)
    | ~Some_vt(cache) => let
            val+ ~FontTextCache(key, layout, px, tail) = cache
            val () = buf_free(key)
            val () = font_text_chain_release(tail)
        in
            FontSpanAccepted(layout)
        end

fn session_plan{l:nat}(
    f: !Font,
    session: &FontTextSession >> _,
    source: !Buf,
    length: int(l)
):<1> FontSpanRead = let
    val+ ~FontTextSession(assets, cache, primary, fallback, metrics, spare) = session
    val px = font_get_px(f)
    val options: FontSpanOptions = @{
        primary = primary,
        fallback = fallback,
        scale = @{xPpem = px, yPpem = px}
    }
    val (hit, remaining) = font_text_cache_select(cache, f, source, length, px)
    val result = selected_plan(hit, f, assets, source, length, options)
    val () =
        session := FontTextSession(
            assets,
            font_text_cache_head(remaining),
            primary,
            fallback,
            metrics,
            spare
        )
in
    result
end

fn dispatch{l:nat}(
    f: !Font,
    state: &Option_vt(FontTextSession) >> _,
    source: !Buf,
    length: int(l)
):<1> FontSpanRead =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            FontSpanRejected(SpanContext())
        end
    | @Some_vt(session) => let
            val result = session_plan(f, session, source, length)
            prval () = fold@(state)
        in
            result
        end

implement font_text_row_plan(f, source, length) = let
    var state = font_text_take(f)
    val result = dispatch(f, state, source, length)
    val () = font_text_put(f, state)
in
    result
end
