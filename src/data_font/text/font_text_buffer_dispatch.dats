#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_font/text/font_text_draw.sats"

implement font_draw_buf(f, r, x, y, b, n, color) =
    if font_text_active(f) then
        font_text_result_pixels(f, font_text_draw(f, r, b, n, x, y, color))
    else
        font_text_inactive(f)

implement font_width_buf(f, r, b, n) =
    if font_text_active(f) then
        font_text_result_pixels(f, font_text_width(f, b, n))
    else
        font_text_inactive(f)

(* The copied source is the slice, no more: its length is the text's. *)
fn slice_drawn(
    f: !Font,
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    source: Buf,
    color: uint
):<1> PxNat = let
    val result = font_text_draw(f, r, source, buf_len(source), x, y, color)
    val () = buf_free(source)
in
    font_text_result_pixels(f, result)
end

implement font_draw_at(f, r, x, y, b, start, n, color) =
    if font_text_active(f) then (
        case+ font_text_raw_length(n) of
        | @{usable = false, size = _} => font_text_source_rejected(f)
        | @{usable = true, size = k} =>
            case+ font_text_slice_source(b, start, k) of
            | ~FontTextSourceRejected() => font_text_source_rejected(f)
            | ~FontTextSourceReady(source) => slice_drawn(f, r, x, y, source, color)
    ) else
        font_text_inactive(f)

implement font_draw_scaled_buf(f, r, x, y, b, n, color, num, den) =
    if font_text_active(f) then
        font_text_scaled_buffer(f, r, x, y, b, n, color, num, den)
    else
        font_text_inactive(f)

implement font_width_scaled_buf(f, r, b, n, num, den) =
    if font_text_active(f) then
        font_text_scaled_width(f, b, n, num, den)
    else
        font_text_inactive(f)
