#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/slant_dots.sats"

fun dots{n:nat | n <= PX_MAX}{m:nat | m <= n} .<m>. (
    r: !Rend,
    x: SlantPlace,
    y: SlantPlace,
    way: Slant,
    n: int(n),
    m: int(m),
    thick: WindowH,
    c: uint
):<1> void =
    if m > 0 then let
        val i = n - m
        val at_y = (
            case+ way of
            | SlantDown() => y + i
            | SlantUp() => y - i
        ): DrawPlace
        val () = rend_rect(r, x + i, at_y, thick, thick, c)
    in
        dots(r, x, y, way, n, m - 1, thick, c)
    end else
        ()

implement slant_dots(r, x, y, way, n, m, thick, c) = dots(r, x, y, way, n, m, thick, c)
