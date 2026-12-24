(* What the Windows window asks of the directory that draws in it (src/surf_dx_win32, src/surf_cpu_win32), and what
   that directory may know of the window. Every call here is made by the main thread. *)
staload "foundation/pixel.sats"
staload "win/win.sats"
#if defined(ANTHRACITE_GFX_CPU)
#then
staload STATE = "surf_cpu_win32/surf_state.sats"
#else
staload STATE = "surf_dx_win32/surf_state.sats"

#endif

vtypedef Surface = $STATE.SurfState

datavtype SurfaceOpening =
    | SurfaceReady of Surface
    (* logged; the window does not open (PlatNoSurface) *)
    | SurfaceRefused

(* Over the window, an HWND, which is there and not shown yet; w and h are its client area in pixels. *)
fun surface_open(window: ptr, w: PxPos, h: PxPos):<1> SurfaceOpening
(* Before the window is destroyed, and after rend_close. *)
fun surface_close(window: ptr, surface: Surface):<1> void

(* Windows asks for the client area again (WM_PAINT): the last frame is shown once more, stretched if the window has
   another size by now. This is also asked while the user moves or sizes the window, when Windows runs a message loop
   of its own and the program draws no frame. *)
fun surface_exposed(window: ptr, surface: !Surface):<1> void

(* What of mem_live (mem.sats) the surface holds. *)
fun surface_bytes(surface: !Surface):<> Nat

(* The window of an open Plat. *)
fun w32_window(p: !Plat):<> ptr
(* The surface of an open Plat, and next in its place. *)
fun w32_surface_exchange(p: !Plat, next: Surface):<!wrt> Surface
