#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
#include "data_font/text/font_text_frame.hats"

implement font_text_frame$body<FontTextResultOf(1),FontTextNone,FontTextNone> (
    f,
    cache,
    n,
    env,
    extra
) = let
    val+ FontTextCache(key, layout, px, tail) = cache
in
    font_text_valued(font_span_direction(layout))
end

implement font_text_direction_code(f, b, length) =
    font_text_frame<FontTextResultOf(1),FontTextNone,FontTextNone>(
        f,
        b,
        length,
        FontTextNone(),
        FontTextNone()
    )
