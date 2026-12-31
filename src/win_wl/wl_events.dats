(* The events of the Wayland window (win/win_events.sats): each is in the program's words already
   (win_wl/wl_client.sats), and is taken from the queue here. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "flag.sats"
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "mem.sats"
staload "os/wake.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win/system_news.sats"
staload "win_wl/win_state.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_link.sats"

(* Something to tell is there, or was waited for once. *)
fn event_awaited(p: !Plat):<1> void =
    if plat_pending(p) > 0 then
        ()
    else let
        (* no action: without an event the next one is none, and the program asks again *)
        val _ = plat_wait(p, ~1)
    in
    end

(* A window whose connection is lost runs no longer than until the program is told to close it: there is
   nothing to wait for any more. *)
fn is_over(client: &Client, kind: EvKind):<> bool =
    if client_is_lost(client) then
        is_kind_ev(kind, KindClose())
    else
        false

implement plat_next(p) = let
    val () = event_awaited(p)
    val+ @WL_WIN(r) = p
    val+ @WIN_LINK(link) = r.link
    val event = event_take(link.client, r.text)
    val over = is_over(link.client, event.raw.kind)
    val () = fold@(r.link)
    val () = r.text_n := event.typed
    val () = r.ask := event.ask
    val () = r.which := event.which
    val () = if over then r.running := Off else ()
    val () = fold@(p)
in
    event.raw
end

implement plat_key_text(p) = let
    val+ @WL_WIN(r) = p
    val text = r.text
    val () = r.text := bufn_make(KEY_TEXT_BYTES)
    val n = r.text_n
    val () = fold@(p)
in
    @(text, n)
end

(* a desktop has no news of this kind *)
implement plat_news(p) = NewsNone()

(* the keys of a desktop come one by one *)
implement plat_shows_field(p) = false

implement plat_field(p, field) = ()

implement plat_keyboard_up(p) = ()

implement plat_go_behind(p) = ()
