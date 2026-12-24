(* What the X11 window asks of the directory that draws in it (src/surf_gl_x11 and its like): the visual the window is
   made with, and the surface over the window once it is there. *)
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

(* The server threw away some of what the window showed (an Expose event). *)
fun surface_exposed(surface: !Surface):<!wrt> void

(* The connection and the window of an open Plat, for the surface to show a frame in. *)
fun x11_connection(p: !Plat):<> @(ptr, ulint)
(* The surface of an open Plat, and next in its place. *)
fun x11_surface_exchange(p: !Plat, next: Surface):<!wrt> Surface
