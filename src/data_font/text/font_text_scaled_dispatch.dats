#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_font/private/font_math.sats"
staload "data_font/text/font_text_draw.sats"

fun ppem(px: int, num: int, den: int): int = let
    val product = g0int2int_int_llint(px) * g0int2int_int_llint(num)
    val value = product / g0int2int_int_llint(den)
in
    if value < 1LL then
        1
    else if value > 96LL then
        96
    else
        airlock_i32(value)
end

implement font_text_scaled_buffer(f, r, x, y, b, n, color, num, den) = let
    val numerator = if igt(num, 0) then num else 1
    val denominator = if igt(den, 0) then den else 1
    val old = font_get_px(f)
    val size = ppem(old, numerator, denominator)
    val baseline = font_finite(n_i2d(y) + n_i2d(font_asc(f)) * font_ratio(size, old))
    val () = font_set_px_val(f, size)
    val result = font_text_draw_baseline(f, r, b, n, n_i2d(x), baseline, color)
    val () = font_set_px_val(f, old)
in
    font_text_result_pixels(result)
end

implement font_text_scaled_width(f, b, n, num, den) = let
    val old = font_get_px(f)
    val () = font_set_px_val(f, ppem(old, num, den))
    val result = font_text_width(f, b, n)
    val () = font_set_px_val(f, old)
in
    font_text_result_pixels(result)
end

fun scaled_copy(
    f: !Font,
    r: !Rend,
    x: int,
    y: int,
    source: Buf,
    n: int,
    color: uint,
    num: int,
    den: int
): [n:nat] int(n) = let
    val result = font_text_scaled_buffer(f, r, x, y, source, n, color, num, den)
    val () = buf_free(source)
in
    result
end

implement font_draw_scaled(f, r, x, y, p, n, color, num, den) =
    if font_text_active(f) then (
        case+ font_text_raw_source(p, n) of
        | ~FontTextSourceRejected() => font_text_source_rejected()
        | ~FontTextSourceReady(source) => scaled_copy(f, r, x, y, source, n, color, num, den)
    ) else
        font_text_inactive()
