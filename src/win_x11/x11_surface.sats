(* What the X11 window asks of the directory that draws in it (src/surf_gl_x11 and its like): the visual the window is
   made with, and the surface over the window once it is there. *)
staload "flag.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/win.sats"
#if defined(ANTHRACITE_GFX_CPU)
#then
staload STATE = "surf_cpu_x11/surf_state.sats"
#else
staload STATE = "surf_gl_x11/surf_state.sats"

#endif

vtypedef Surface = $STATE.SurfState
(* What the choice of the visual leaves for the surface. *)
vtypedef SurfaceConfig = $STATE.SurfConfig

(* The bits of a pixel of the chosen visual: X visuals have at most 32. *)
stadef VISUAL_DEPTH_MAX = 32
typedef VisualDepth = natLte(VISUAL_DEPTH_MAX)

datavtype SurfaceChoice =
    | SurfaceChosen of (SurfaceConfig, ptr, VisualDepth)
    (* the server has no visual the drawing can show in *)
    | SurfaceNoVisual

fun surface_choose{s:int}(dpy: ptr, screen: int(s)):<1> SurfaceChoice

datavtype SurfaceOpening =
    | SurfaceReady of Surface
    (* logged; what the choice left is freed *)
    | SurfaceRefused

fun surface_open(dpy: ptr, win: ulint, config: SurfaceConfig):<1> SurfaceOpening
(* Before the window is destroyed. *)
fun surface_close(dpy: ptr, surface: Surface):<1> void

(* The connection and the window of an open Plat, for the surface to show a frame in. *)
fun x11_connection(p: !Plat):<> @(ptr, ulint)

(* ---- For a surface that sends pixels ---- *)

(* The server threw away some of what the window showed (an Expose event): a surface that sends only what
   changed owes all of the next frame. *)
fun surface_exposed(surface: !Surface):<!wrt> void
(* Whether it did since this was asked last. Off with a surface that sends every frame whole. *)
fun x11_exposed_taken(p: !Plat):<!wrt> Toggle

(* How the server reads a pixel. *)
datatype PixelReading =
    (* each colour has bits of its own in it *)
    | PixelTrueColor
    (* as a place in a table of colours, or as a shade *)
    | PixelOther

(* The visual that a window of a screen has when it is asked for no other. *)
typedef DefaultVisual = @{
    visual = ptr,
    reading = PixelReading,
    (* the bits of a pixel, and which of them each colour has *)
    depth = [d:int] int(d),
    red = ulint,
    green = ulint,
    blue = ulint
}

fun x11_default_visual{s:int}(dpy: ptr, screen: int(s)):<!ref> DefaultVisual

(* The rows y0 .. y1 of a frame, put where they are in it into a window that has the default visual. The
   frame is h rows of w pixels from first on, with nothing between them; a pixel is the bytes blue,
   green, red and one that is not shown. The pixels are read where they lie, before this returns. *)
fun x11_rows_put
    {l:addr}
    {c,w,h,n:int | 0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX; n <= c; 4 * n <= I32_MAX}
    {y0,y1:nat | y0 < y1; y1 <= h}
(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | p: !Plat,
    first: ptr(l),
    w: int(w),
    h: int(h),
    y0: int(y0),
    y1: int(y1)
):<1> void
(* What was asked of the server goes out now. *)
fun x11_flush(p: !Plat):<!wrt> void
