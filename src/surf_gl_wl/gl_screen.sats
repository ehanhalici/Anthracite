(* The surfaces frames are drawn into: how one is made for a size, how its buffers come back from the window's
   places, and how it goes. Over the calls of surf_gl_wl/gbm.sats and surf_gl_wl/egl.sats; nothing here knows of
   the connection. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "os_posix/descriptor.sats"
staload "win_wl/wl_surface.sats"
staload "surf_gl_wl/card_places.sats"
staload "surf_gl_wl/surf_state.sats"

(* What every surface is made over. *)
typedef Card(l:addr,p:addr) = @{
    device = ptr(l),
    display = ptr(p),
    config = ptr
}

(* ---- One surface ---- *)

(* The index is how many there are. *)
datavtype ScreenMaking(l:addr,p:addr,int) =
    | ScreenMade(l, p, 1) of Screen(l, p, 0, false)
    | ScreenNotMade(l, p, 0) of ()

fun screen_make{l,p:agz}{d,n,o:int}(
    device: !GbmDevice(l, d, n) >> GbmDevice(l, d, n + m), display: !EglDisplay(
        p,
        l,
        o
    ) >> EglDisplay(p, l, o + m) | card: Card(l, p),
    layouts: !Layouts,
    w: PxPos,
    h: PxPos
):<!wrt> #[m:int] ScreenMaking(l, p, m)
(* Nothing draws in it any more; the buffers the compositor has not read yet are its own from here on, which
   the kernel keeps for it. *)
fun screen_free{l,p:agz}{d,n,o:int}{k:nat}(
    device: !GbmDevice(l, d, n) >> GbmDevice(l, d, n - 1), display: !EglDisplay(
        p,
        l,
        o
    ) >> EglDisplay(p, l, o - 1) | card: Card(l, p),
    screen: Screen(l, p, k, false)
):<!wrt> void

(* The buffers that the compositor has read go back to the surface. *)
fun screen_returned{l:agz}{p:addr}{k:nat}{current:bool}(
    screen: !Screen(l, p, k, current) >> Screen(l, p, m, current),
    shown: PlacesShown
):<!wrt> #[m:nat | m <= k] void

(* How many of its buffers are out. *)
fun screen_count{l,p:addr}{k:nat | k <= FRAMES_OUT_MAX}{current:bool}(
    screen: !Screen(l, p, k, current)
):<> int(k)

(* ---- The surfaces of earlier sizes ---- *)

(* The same of each of them; the ones the compositor has nothing of any more are gone. *)
fun retired_returned{l,p:agz}{d,b,o:int}{n:nat}(
    device: !GbmDevice(l, d, b + n) >> GbmDevice(l, d, b + m), display: !EglDisplay(
        p,
        l,
        o + n
    ) >> EglDisplay(p, l, o + m) | card: Card(l, p),
    retired: &Retired(l, p, n) >> Retired(l, p, m),
    shown: PlacesShown
):<!wrt> #[m:nat | m <= n] void
fun retired_free{l,p:agz}{d,b,o:int}{n:nat}(
    device: !GbmDevice(l, d, b + n) >> GbmDevice(l, d, b), display: !EglDisplay(
        p,
        l,
        o + n
    ) >> EglDisplay(p, l, o) | card: Card(l, p),
    retired: Retired(l, p, n)
):<!wrt> void

fun retired_count{l,p:addr}{n:nat | n <= FRAME_PLACES}(retired: !Retired(l, p, n)):<> int(n)

(* ---- A frame ---- *)

(* A frame that was drawn, on its way to the compositor. *)
datavtype FrameTaking =
    | {d:nat} FrameTaken of (FdHeld(d) | int(d), CardBuffer)
    (* the compositor has as many frames as there can be out: the one that was drawn stays where it is *)
    | FrameKept of ()
    (* the driver did not give it out: at which step *)
    | FrameStuck of string

(* The frame of w to h pixels that was drawn since the last one is locked for the place, where nothing is. *)
fun frame_take{l,p:agz}{o:int}{k:nat | k <= FRAMES_OUT_MAX}(
    display: !EglDisplay(p, l, o) | card: Card(l, p),
    screen: !Screen(l, p, k, true) >> Screen(l, p, m, true),
    layouts: !Layouts,
    place: FramePlace,
    w: PxPos,
    h: PxPos
):<!wrt> #[m:nat | k <= m; m <= FRAMES_OUT_MAX] FrameTaking
