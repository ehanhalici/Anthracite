#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_font/private/font_math.sats"
staload "data_font/text/font_text_draw.sats"

(* px * num / den, held to 1 .. 96 (FONT_PX_MAX), a size the Font takes as it is. The product of two ints is exact in 64 bits. A product below 1
   is below 1 after any division by a positive divisor, and a divisor below 1 is one the callers
   never pass (num and den are positive: scaled_buffer clamps them to 1, scaled_width types them). *)
fn ppem(px: FontPx, num: int, den: int):<1> [s:int | 1 <= s; s <= FONT_PX_MAX] int(s) = let
    val [p:int] pixels = llint_of_any_int(px)
    val [n:int] numerator = llint_of_any_int(num)
    prval pf = mul_make{p,n}()
    prval () = arith_mul_bound_lemma{2147483648,2147483648}(pf)
    val product = llint_mul(pixels, numerator)
    val divisor = llint_of_any_int(den)
in
    if product < 1LL then
        1
    else if divisor < 1LL then
        1
    else let
        val value = llint_ndiv(product, divisor)
    in
        if value < 1LL then
            1
        else if value > 96LL then
            96
        else
            int_of_llint(value)
    end
end

implement font_text_scaled_buffer(f, r, x, y, b, n, color, num, den) = let
    val numerator = if igt(num, 0) then num else 1
    val denominator = if igt(den, 0) then den else 1
    val old = font_get_px(f)
    val size = ppem(old, numerator, denominator)
    val baseline = font_finite(n_i2d(y) + n_i2d(font_asc(f)) * font_ratio(size, old))
    val () = font_set_px_of(f, size)
    val result = font_text_draw_baseline(f, r, b, n, n_i2d(x), baseline, color)
    val () = font_set_px_of(f, old)
in
    font_text_result_pixels(result)
end

implement font_text_scaled_width(f, b, n, num, den) = let
    val old = font_get_px(f)
    val () = font_set_px_of(f, ppem(old, num, den))
    val result = font_text_width(f, b, n)
    val () = font_set_px_of(f, old)
in
    font_text_result_pixels(result)
end
