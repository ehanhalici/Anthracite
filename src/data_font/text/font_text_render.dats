#include "data_font/private/font_text_internal.hats"
#include "data_font/text/font_text_pixels.hats"
#include "foundation/arith_strict.hats"
#include "data_font/text/font_text_frame.hats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/span/font_span_paint.sats"
staload "data_font/text/private/font_text_dispatch.sats"

typedef FontTextDrawAt = @{
    x = double,
    y = double,
    color = uint
}

implement font_text_frame$body<FontTextPixels,Rend,FontTextDrawAt> (f, cache, r, at) = let
    val+ FontTextCache(key, layout, px, tail) = cache
    val outcome = font_span_paint(f, r, layout, PaintWhole, at.x, at.y, at.color)
in
    font_text_raster_pixels(f, outcome, pixels(font_span_width(layout)))
end

(* Raw text is copied into the session's spare buffer (no buffer per call). *)
fn raw_active{n:nat}(
    f: !Font,
    r: !Rend,
    session: &FontTextSession >> FontTextSession,
    p: ptr,
    length: int(n),
    at: FontTextDrawAt
):<1> FontTextPixels = let
    val+ @FontTextSession(assets, held, primary, fallback, metrics, spare) = session
    val () = buf_clear(spare)
    val () = buf_append(spare, p, length)
    val result = font_text_shaped<FontTextPixels,Rend,FontTextDrawAt>(
        f,
        assets,
        held,
        primary,
        fallback,
        spare,
        length,
        r,
        at
    )
    prval () = fold@(session)
in
    result
end

fn raw_draw{n:nat}(
    f: !Font,
    r: !Rend,
    state: &Option_vt(FontTextSession) >> _,
    p: ptr,
    length: int(n),
    at: FontTextDrawAt
):<1> FontTextPixels =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            font_text_unready()
        end
    | @Some_vt(session) => let
            val result = raw_active(f, r, session, p, length, at)
            prval () = fold@(state)
        in
            result
        end

implement font_text_draw_raw(f, r, p, length, x, y, color) = let
    var state = font_text_take(f)
    val result = raw_draw(
        f,
        r,
        state,
        p,
        length,
        @{x = n_i2d(x), y = n_i2d(y) + n_i2d(font_asc(f)), color = color}
    )
    val () = font_text_put(f, state)
in
    result
end

implement font_text_draw_baseline(f, r, b, length, x, y, color) =
    font_text_frame<FontTextPixels,Rend,FontTextDrawAt>(
        f,
        b,
        length,
        r,
        @{x = x, y = y, color = color}
    )

implement font_text_draw(f, r, b, length, x, y, color) =
    font_text_draw_baseline(f, r, b, length, n_i2d(x), n_i2d(y) + n_i2d(font_asc(f)), color)
