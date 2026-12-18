#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"

implement font_text_cache_matches(cache, f, b, length, px) = let
    val+ FontTextCache(key, layout, size, tail) = cache
in
    font_text_entry_matches(key, layout, size, f, b, length, px)
end

implement font_text_entry_matches(key, layout, size, f, b, length, px) =
    ieq(size, px)
        andalso ieq(buf_len(key), length)
        andalso buf_range_eq(key, 0, b, 0, buf_len(key))
        andalso font_run_ready(font_span_check(f, layout))
