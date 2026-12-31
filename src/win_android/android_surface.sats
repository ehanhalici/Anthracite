(* What the Android window asks of the directory that draws in it (src/surf_gl_android). Android takes the window away
   when the program leaves the screen and gives another when it comes back: between the two there is none, and what is
   drawn is seen by nobody. *)
staload "win_android/native_window.sats"
staload STATE = "surf_gl_android/surf_state.sats"

vtypedef Surface = $STATE.SurfState

datavtype SurfaceOpening =
    | SurfaceReady of Surface
    (* logged; the window is released and the program does not start (PlatNoSurface) *)
    | SurfaceRefused of ()

fun surface_open{l:agz}(held: WindowHeld(l) | window: ptr(l)):<1> SurfaceOpening
fun surface_close(surface: Surface):<1> void
(* The frames go into this window from now on; the one before, when there is one, is released. *)
fun surface_shown{l:agz}(held: WindowHeld(l) | surface: &Surface >> _, window: ptr(l)):<1> void
(* Nothing draws into the window any more, and it is released. *)
fun surface_hidden(surface: &Surface >> _):<1> void
