#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_font/text/font_text_draw.sats"

implement font_draw(f, r, x, y, p, n, color) =
    if font_text_active(f) then (
        case+ font_text_raw_length(n) of
        | @{usable = true, size = k} =>
            font_text_result_pixels(font_text_draw_raw(f, r, p, k, x, y, color))
        | @{usable = false, size = _} => font_text_source_rejected()
    ) else
        font_text_inactive()

implement font_width(f, r, p, n) =
    if font_text_active(f) then (
        case+ font_text_raw_length(n) of
        | @{usable = true, size = k} => font_text_result_pixels(font_text_width_raw(f, p, k))
        | @{usable = false, size = _} => font_text_source_rejected()
    ) else
        font_text_inactive()

extern fun text_active_export(f: !Font):<1> int = "ext#anth_font_text_active"

implement text_active_export(f) = if font_text_active(f) then 1 else 0

implement font_text_inactive() = let
    val () = println!("event=font_text status=failed reason=no_native_session")
in
    0
end
