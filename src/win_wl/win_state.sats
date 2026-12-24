(* What the Wayland window holds (win/win.sats Plat). *)
staload "flag.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "os/wake.sats"
staload "os_posix/descriptor.sats"
staload "win/event_words.sats"
staload "win/input.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_link.sats"
#if defined(ANTHRACITE_GFX_CPU)
#then
staload SURFACE = "surf_cpu_wl/surf_state.sats"
#else
staload SURFACE = "surf_gl_wl/surf_state.sats"

#endif

(* What the directory that draws in the window (src/surf_cpu_wl, src/surf_gl_wl) keeps: it is made inside
   plat_open, when the window has its first size, over the gate of win_wl/wl_surface.sats, and is gone before
   the window is. A drawing function finds it in the Plat, beside the link. *)
vtypedef Surface = $SURFACE.SurfState

datavtype SurfaceOpening =
    | SurfaceReady of Surface
    (* logged; the window does not open (PlatNoSurface) *)
    | SurfaceRefused of ()

(* Implemented there. *)
fun surface_open(link: !WinLink):<1> SurfaceOpening
fun surface_close(link: !WinLink, surface: Surface):<1> void
(* The frames from the next one on have this size; none is being drawn now. A surface whose frames are drawn
   straight into the buffers makes them anew here, since at the end of a frame it is too late. *)
fun surface_fit(link: !WinLink, surface: !Surface, w: PxPos, h: PxPos):<1> void

(* What a KindSelReq asks the contents of a selection for (win_wl/wl_client.sats SelectionAsk). *)
datavtype WinRequest =
    | RequestNothing of ()
    (* the compositor is to be told in which form they can be had *)
    | RequestForm of SelectionName
    (* they are to be pasted into this window *)
    | RequestOwnPaste of ()
    (* they are to go into the pipe, in that form *)
    | {d:nat} RequestBytes of (FdHeld(d) | int(d), SelectionForm)

datavtype WinState =
    WL_WIN of @{
        link = WinLink,
        surface = Surface,
        w = PxPos,
        h = PxPos,
        (* what else ends a wait, besides the connection; ~1 is nothing *)
        wake = Wake,
        running = Toggle,
        (* of the event taken last: the bytes its key typed, how many they are, and what it asks *)
        text = BufN(KEY_TEXT_BYTES),
        text_n = TextCount(KEY_TEXT_BYTES),
        ask = SelectionAsk,
        which = SelectionName
    }
