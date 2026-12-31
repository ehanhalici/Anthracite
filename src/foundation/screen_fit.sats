(* How the program's pixels lie on the screen. The interface is laid out in pixels of its own; a screen with finer ones
   shows each of them as several. On the desktops the two are the same, and nothing here changes a number.

   Only what is drawn is finer: the edges (gfx_gl/gl_device.dats) and the ink of the glyphs
   (data_font/private/font_metrics.sats). A place, a width and an advance are the program's own everywhere. *)
staload "foundation/pixel.sats"
staload "foundation/arith.sats"

(* How many pixels of the screen one of the program is across, in 64ths. *)
stadef DENSITY_ONE = 64
stadef DENSITY_MAX = 512

macdef DENSITY_ONE = 64

typedef Density = [d:int | DENSITY_ONE <= d; d <= DENSITY_MAX] int(d)

(* A screen of w x h pixels of its own. *)
typedef ScreenFit = @{
    density = Density,
    w = PxPos,
    h = PxPos
}

(* Every pixel of the program is one of the screen. *)
fun screen_as_is(w: PxPos, h: PxPos):<> ScreenFit
(* The density nearest to any number of 64ths. *)
fun density_nearest{n:int}(told: int(n)):<> Density
fun density_ratio(d: Density):<> double
(* The program's pixels that cover a side of the screen: the last one may stand out of it. *)
fun fitted_side(side: PxPos, d: Density):<> PxPos
(* The screen's pixel an edge of the program falls on: the one before it, and the one after. An edge past 2^30 is beyond
   every screen, and held there. *)
fun edge_before{v:nat | v <= I32_MAX}(v: int(v), d: Density):<> [n:nat | n <= 1073741824] int(n)
fun edge_after{v:nat | v <= I32_MAX}(v: int(v), d: Density):<> [n:nat | n <= 1073741824] int(n)
