(* The Wayland window: win/win.sats and the waiting of win/win_events.sats over the connection
   (win_wl/wl_link.sats). Its events are told in wl_events.dats, its selections in wl_clipboard.dats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "flag.sats"
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "mem.sats"
staload "os/stop_signal.sats"
staload "os/wake.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win_wl/win_state.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_link.sats"

(* ---- Opening and the end ---- *)

(* The first size is the one the compositor gave the window, which it is told once more as an event. *)
fn first_size(link: !WinLink):<> @(PxPos, PxPos) = let
    val+ @WIN_LINK(r) = link
    val size = window_size(r.client)
    val () = fold@(link)
in
    size
end

fn plat_over(link: WinLink, surface: Surface):<1> Plat = let
    val @(w, h) = first_size(link)
in
    WL_WIN(@{
        link = link,
        surface = surface,
        w = w,
        h = h,
        wake = ~1,
        running = On,
        text = bufn_make(KEY_TEXT_BYTES),
        text_n = 0,
        ask = AskNothing(),
        which = OfClipboard()
    })
end

implement plat_open() =
    case+ link_open() of
    | ~LinkRefused() => PlatRefused(PlatNoDisplay())
    | ~LinkReady(link) => (
            case+ surface_open(link) of
            | ~SurfaceReady(surface) => PlatReady(plat_over(link, surface))
            | ~SurfaceRefused() => let
                    val () = link_close(link)
                in
                    PlatRefused(PlatNoSurface())
                end
        )

implement plat_close(p) = let
    val+ ~WL_WIN(r) = p
    val () = surface_close(r.link, r.surface)
    val () = link_close(r.link)
in
    bufn_free(r.text)
end

(* ---- The state ---- *)

(* a pixel of the program is one of the screen *)
implement plat_fit(p) = let
    val @(w, h) = platform_dimensions(p)
in
    screen_as_is(w, h)
end

implement platform_dimensions(p) = let
    val+ @WL_WIN(r) = p
    val size = @(r.w, r.h)
    val () = fold@(p)
in
    size
end

implement plat_set_wh(p, w, h) = let
    val+ @WL_WIN(r) = p
    val () = r.w := w
    val () = r.h := h
    val () = surface_fit(r.link, r.surface, w, h)
in
    fold@(p)
end

implement plat_running(p) = let
    val+ @WL_WIN(r) = p
    val running = r.running
    val () = fold@(p)
in
    if stop_signal_came() then Off else running
end

implement plat_stop(p) = let
    val+ @WL_WIN(r) = p
    val () = r.running := Off
in
    fold@(p)
end

(* the frames lie in memory shared with the compositor *)
implement plat_frame_bytes(p) = 0

(* A Wayland compositor speaks to input methods for the program, by a protocol of its own that the window does
   not know yet: dead accents and the compose key are read here (win/typing.sats). *)
implement plat_ensure_im(p) = let
    val+ WL_WIN(_) = p
in
end

(* ---- Waiting ---- *)

implement plat_pending(p) = let
    val+ @WL_WIN(r) = p
    val+ @WIN_LINK(link) = r.link
    val waiting = events_waiting(link.client)
    val n = (
        if stop_signal_came() then
            0
        else if waiting > 0 then
            waiting
        else let
            val () = link_go(link)
        in
            events_waiting(link.client)
        end
    ): Nat
    val () = fold@(r.link)
    val () = fold@(p)
in
    n
end

(* What there is after the wait: an event, or how many had news. What woke it may be no event yet, a part of a
   message or of a paste, as with a connection to any window system. *)
fn events_after{k:int | k >= ~1}(
    link: &LinkState >> _,
    ready: int(k)
):<1> [r:int | r >= ~1] int(r) =
    if stop_signal_came() then
        0
    else let
        val () = link_go(link)
    in
        if events_waiting(link.client) > 0 then
            1
        else
            ready
    end

fn events_awaited{ms:int}(
    link: &LinkState >> _,
    wake: &Wake >> _,
    ms: int(ms)
):<1> [r:int | r >= ~1] int(r) = let
    val () = link_go(link)
in
    if stop_signal_came() then
        0
    else if events_waiting(link.client) > 0 then
        1
    else let
        val ready = link_listen(link, wake, ms)
    in
        events_after(link, ready)
    end
end

implement plat_wait(p, ms) = let
    val+ @WL_WIN(r) = p
    val+ @WIN_LINK(link) = r.link
    val n = events_awaited(link, r.wake, ms)
    val () = fold@(r.link)
in
    fold@(p);
    n
end

implement plat_also_wake(p, wake) = let
    val+ @WL_WIN(r) = p
    val () = if wake >= 0 then r.wake := wake else ()
in
    fold@(p)
end
