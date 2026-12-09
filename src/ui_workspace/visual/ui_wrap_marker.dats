#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "core_render/render.sats"
staload "ui_workspace/visual/ui_wrap_marker.sats"

implement ui_wrap_marker(r, x, y, color) = let
    val () = rend_rect(r, iadd(x, 8), iadd(y, 4), 1, 6, color)
    val () = rend_rect(r, iadd(x, 3), iadd(y, 9), 6, 1, color)
    val () = rend_rect(r, iadd(x, 1), iadd(y, 9), 1, 1, color)
    val () = rend_rect(r, iadd(x, 2), iadd(y, 8), 1, 3, color)
in
    rend_rect(r, iadd(x, 3), iadd(y, 7), 1, 5, color)
end
