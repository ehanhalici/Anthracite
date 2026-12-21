#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache_types.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/atlas/private/font_cache_work.sats"

implement font_cache_read(row, g) =
    fill_g(g, row.ax, row.bx, row.top, row.bw, row.bh, row.x0, row.y0)

implement font_cache_write(f, slot, key, g) = let
    val m = g
in
    cache_set_row(
        f,
        slot,
        @{
            used = 1,
            kind = font_cache_kind_code(key.kind),
            style = font_cache_style_code(key.style),
            value = key.value,
            ppem = key.ppem,
            ax = m.ax,
            bx = m.bx,
            top = m.top,
            bw = m.bw,
            bh = m.bh,
            x0 = m.x0,
            y0 = m.y0
        }
    )
end
