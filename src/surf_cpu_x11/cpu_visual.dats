(* The judgement of cpu_visual.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "win_x11/x11_surface.sats"
staload "surf_cpu_x11/cpu_visual.sats"

(* The bits of the three colours in a pixel of a frame. *)
macdef RED_BITS = 0xFF0000UL
macdef GREEN_BITS = 0xFF00UL
macdef BLUE_BITS = 0xFFUL

fn colors_fit(red: ulint, green: ulint, blue: ulint):<> bool =
    red = RED_BITS andalso green = GREEN_BITS andalso blue = BLUE_BITS

fn depth_fit{d:int | d == 24 || d == 32}(
    depth: int(d),
    red: ulint,
    green: ulint,
    blue: ulint
):<> VisualFit(d) =
    if colors_fit(red, green, blue) then
        VisualFits()
    else
        VisualOtherColors()

implement visual_fit(reading, depth, red, green, blue) =
    case+ reading of
    | PixelOther() => VisualNotTrueColor()
    | PixelTrueColor() =>
        if depth = 24 then
            depth_fit(depth, red, green, blue)
        else if depth = 32 then
            depth_fit(depth, red, green, blue)
        else
            VisualOtherDepth()
