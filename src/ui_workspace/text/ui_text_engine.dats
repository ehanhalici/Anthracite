#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "ui_workspace/text/ui_text_engine.sats"
staload "mem.sats"
staload "data_font/text/font_text_types.sats"

implement ui_text_line_direction_code(f, b, n) =
    if font_text_active(f) then
        font_text_result_pixels(font_text_direction_code(f, b, n))
    else
        font_text_inactive()
