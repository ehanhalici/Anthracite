#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_document_metrics.sats"

implement font_document_line_height(f, minimum) = let
    val metrics = font_document_metrics(f)
    val height = checked_nat("font_document_line_height", metrics.height)
    val floor = airlock_int(minimum)
in
    if floor > height then floor else height
end
