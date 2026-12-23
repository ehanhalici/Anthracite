#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
staload "foundation/work_tally.sats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_font/text/font_text_draw.sats"

implement font_draw(f, r, x, y, p, n, color) =
    if font_text_active(f) then
        font_text_result_pixels(f, font_text_draw_raw(f, r, p, n, x, y, color))
    else
        font_text_inactive(f)

implement font_width(f, r, p, n) =
    if font_text_active(f) then
        font_text_result_pixels(f, font_text_width_raw(f, p, n))
    else
        font_text_inactive(f)

extern fun text_active_export(f: !Font):<1> int = "ext#anth_font_text_active"

implement text_active_export(f) = if font_text_active(f) then 1 else 0

implement font_text_inactive(f) = let
    val () = font_report(f, ReportFont(ReportTextNoSession()))
in
    0
end
