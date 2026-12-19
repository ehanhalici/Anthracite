#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "foundation/pixel.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "data_font/text/font_text.sats"

implement font_document_line_height(f, minimum) = let
    val metrics = font_document_metrics(f)
    val height = metrics.height
    val floor = int_of_llint(llint_of_any_int(minimum))
in
    if floor > height then floor else height
end

implement font_document_line_px(f, minimum) = let
    val metrics = font_document_metrics(f)
in
    max(metrics.height, minimum)
end

implement font_pane_document_line_px(f, lh) =
    if font_text_active(f) then
        font_document_line_px(f, lh)
    else
        lh
