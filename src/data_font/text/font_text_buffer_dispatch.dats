#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_font/text/font_text_draw.sats"

(* A negative length of a buffer is no text: answered as the layout failure it always was. *)
fn length_refused():<1> PxNat = font_text_result_pixels(font_text_layout_error(SpanAnalysis()))

implement font_draw_buf(f, r, x, y, b, n, color) =
    if font_text_active(f) then (
        case+ font_text_raw_length(n) of
        | @{usable = true, size = k} =>
            font_text_result_pixels(font_text_draw(f, r, b, k, x, y, color))
        | @{usable = false, size = _} => length_refused()
    ) else
        font_text_inactive()

implement font_width_buf(f, r, b, n) =
    if font_text_active(f) then (
        case+ font_text_raw_length(n) of
        | @{usable = true, size = k} => font_text_result_pixels(font_text_width(f, b, k))
        | @{usable = false, size = _} => length_refused()
    ) else
        font_text_inactive()

(* The copied source is the slice, no more: its length is the text's. *)
fn slice_drawn(f: !Font, r: !Rend, x: int, y: int, source: Buf, color: uint):<1> PxNat = let
    val result = font_text_draw(f, r, source, buf_len(source), x, y, color)
    val () = buf_free(source)
in
    font_text_result_pixels(result)
end

fn slice_read(b: !Buf, start: int, length: int):<1> FontTextSource =
    case+ font_text_raw_length(start) of
    | @{usable = false, size = _} => FontTextSourceRejected()
    | @{usable = true, size = s} =>
        case+ font_text_raw_length(length) of
        | @{usable = false, size = _} => FontTextSourceRejected()
        | @{usable = true, size = l} => font_text_slice_source(b, s, l)

implement font_draw_at(f, r, x, y, b, start, n, color) =
    if font_text_active(f) then (
        case+ slice_read(b, start, n) of
        | ~FontTextSourceRejected() => font_text_source_rejected()
        | ~FontTextSourceReady(source) => slice_drawn(f, r, x, y, source, color)
    ) else
        font_text_inactive()

implement font_draw_scaled_buf(f, r, x, y, b, n, color, num, den) =
    if font_text_active(f) then (
        case+ font_text_raw_length(n) of
        | @{usable = true, size = k} => font_text_scaled_buffer(f, r, x, y, b, k, color, num, den)
        | @{usable = false, size = _} => length_refused()
    ) else
        font_text_inactive()

implement font_width_scaled_buf(f, r, b, n, num, den) =
    if font_text_active(f) then
        font_text_scaled_width(f, b, n, num, den)
    else
        font_text_inactive()
