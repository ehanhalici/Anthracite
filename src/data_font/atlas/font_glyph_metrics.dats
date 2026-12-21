#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "data_font/resources/font.sats"
staload "data_font/private/font_cache.sats"

implement fill_g(g, ax, bx, top, bw, bh, x0, y0) =
    g := @{ax = ax, bx = bx, top = top, bw = bw, bh = bh, x0 = x0, y0 = y0, ok = On()}
