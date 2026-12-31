(* The events of the Windows window (win/win_events.sats): the messages of Windows are handed to the window function, which
   puts what they mean into the ring, and the program takes it from there. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "os/stop_signal.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win/system_news.sats"
staload "os_win/wait.sats"
staload "win/event_ring.sats"
staload "win_win32/w32_message.sats"
staload "win_win32/w32_numbers.sats"
staload "win_win32/win_state.sats"
staload "win_win32/window_c.sats"
#include "foundation/checked_ix.hats"

(* Windows needs nothing for it: what an input method makes comes as characters. *)
implement plat_ensure_im(p) = ()

(* ---- Messages ---- *)

(* How many messages are handed on before the events they made are taken. *)
#define MESSAGES_AT_ONCE 256

(* Nobody asks this thread to end its messages; if it were asked, the window would get none any more. *)
fn quit_told{l:agz}(rest: !AtRest(l) | at: ptr(l)):<!wrt> void = let
    prval AT_REST(cell) = rest
    val () = at->ended := true
    prval () = rest := AT_REST(cell)
in
end

fun messages_handed_on{l:agz}{k:nat} .<k>. (
    rest: !AtRest(l) | at: ptr(l),
    message: &Message >> _,
    k: int(k)
):<1> void =
    if k = 0 then
        ()
    else if int_word(PeekMessageW(rest | message, the_null_ptr, 0u, 0u, PM_REMOVE)) = 0 then
        ()
    else if message.message = u_of(WM_QUIT) then
        quit_told(rest | at)
    else let
        (* whether it is of a key that types *)
        val _ = TranslateMessage(rest, view@ message | addr@ message)
        (* what the window function answered *)
        val _ = DispatchMessageW(rest, view@ message | addr@ message)
    in
        messages_handed_on(rest | at, message, k - 1)
    end

fn messages_taken(p: !Plat):<1> void = let
    val+ @W32_WIN(rest, _, _ | at, _) = p
    var message: Message?
    val () = message.hwnd := the_null_ptr
    val () = message.message := 0u
    val () = message.wParam := 0ull
    val () = messages_handed_on(rest | at, message, MESSAGES_AT_ONCE)
in
    fold@(p)
end

(* ---- Selections ---- *)

(* What the selections have to tell first, and of which one; it is told once. *)
typedef SelectionNews = @{
    kind = EvKind,
    selection = SelectionName
}

fn selection_news(s: &Selections >> _):<!wrt> SelectionNews =
    if s.clipboard_lost then let
        val () = s.clipboard_lost := false
    in
        @{kind = KindSelClear(), selection = OfClipboard()}
    end else if s.clipboard_due then let
        val () = s.clipboard_due := false
    in
        @{kind = KindSelReq(), selection = OfClipboard()}
    end else if s.primary_due then let
        val () = s.primary_due := false
    in
        @{kind = KindSelReq(), selection = OfPrimary()}
    end else if s.clipboard_paste then let
        val () = s.clipboard_paste := false
    in
        @{kind = KindSelNotify(), selection = OfClipboard()}
    end else if s.primary_paste then let
        val () = s.primary_paste := false
    in
        @{kind = KindSelNotify(), selection = OfPrimary()}
    end else
        @{kind = KindNone(), selection = OfClipboard()}

fn has_news(s: Selections):<> bool =
    s.clipboard_lost
        orelse s.clipboard_due
        orelse s.primary_due
        orelse s.clipboard_paste
        orelse s.primary_paste

(* ---- Events ---- *)

(* How many events wait: those of the ring, or one of a selection. *)
fn events_waiting(p: !Plat):<!ref> [n:nat] int(n) = let
    val+ @W32_WIN(rest, _, _ | at, _) = p
    prval AT_REST(cell) = rest
    val news = has_news(at->selections)
    val count = ring_count(at->ring)
    prval () = rest := AT_REST(cell)
    prval () = fold@(p)
in
    if count > 0 then count else if news then 1 else 0
end

fn is_ending(p: !Plat):<!ref> bool =
    if stop_signal_came() then
        true
    else let
        val+ @W32_WIN(rest, _, _ | at, _) = p
        prval AT_REST(cell) = rest
        val ended = at->ended
        prval () = rest := AT_REST(cell)
        prval () = fold@(p)
    in
        ended
    end

implement plat_pending(p) =
    if is_ending(p) then
        0
    else let
        val waiting = events_waiting(p)
    in
        if waiting > 0 then
            waiting
        else let
            val () = messages_taken(p)
        in
            (* the session may have ended by one of them *)
            if is_ending(p) then 0 else events_waiting(p)
        end
    end

fn raw_of(event: WindowEvent):<> RawEvent =
    @{
        kind = event.kind,
        x = event.x,
        y = event.y,
        button = event.button,
        mods = event.mods,
        key = event.key,
        letter = event.letter
    }

(* The next event there is; KindNone when there is none. *)
fn event_taken(p: !Plat):<!wrt> RawEvent = let
    val+ @W32_WIN(rest, _, _ | at, r) = p
    prval AT_REST(cell) = rest
    val news = selection_news(at->selections)
in
    if is_kind_ev(news.kind, KindNone()) then let
        val slot = ring_take(at->ring, r.text)
        val () = r.text_n := slot.typed
        prval () = rest := AT_REST(cell)
        prval () = fold@(p)
    in
        raw_of(slot.event)
    end else let
        val () = r.told := news.selection
        prval () = rest := AT_REST(cell)
        prval () = fold@(p)
    in
        raw_of(event_bare(news.kind))
    end
end

implement plat_next(p) =
    if plat_pending(p) > 0 then
        event_taken(p)
    else let
        (* what ended the wait is seen in what waits then *)
        val _ = plat_wait(p, ~1)
        val () = messages_taken(p)
    in
        event_taken(p)
    end

implement plat_key_text(p) = let
    val+ @W32_WIN(_, _, _ | _, r) = p
    val text = r.text
    val () = r.text := bufn_make(KEY_TEXT_BYTES)
    val n = r.text_n
    prval () = fold@(p)
in
    @(text, n)
end

(* ---- Waiting ---- *)

(* The two that can end a wait besides a message, those that are there first. *)
fn handles_put(handles: &(@[ptr][2]) >> _, wake: ptr, stop: ptr):<!wrt> natLte(2) =
    if ptr_is_null(wake) then let
        val () = handles.[0] := stop
    in
        if ptr_is_null(stop) then 0 else 1
    end else let
        val () = handles.[0] := wake
        val () = handles.[1] := stop
    in
        if ptr_is_null(stop) then 1 else 2
    end

(* Below 0 is without an end: Windows writes that as the greatest number there is. *)
fn milliseconds(ms: WaitMs):<> uint = if ms < 0 then 0xFFFFFFFFu else u_of(ms)

fn waited(p: !Plat, ms: WaitMs):<1> WaitEnd = let
    val+ @W32_WIN(rest, _, _ | _, r) = p
    var handles = @[ptr][2] (the_null_ptr)
    val n = handles_put(handles, r.wake, stop_wake())
    val code = MsgWaitForMultipleObjectsEx(
        rest | g1int2uint_int_uint(n),
        handles,
        milliseconds(ms),
        QS_ALLINPUT,
        MWMO_INPUTAVAILABLE
    )
    prval () = fold@(p)
in
    wait_end_of(int_word(g0uint2int_uint_int(code)), n)
end

(* Every wait on a handle that broke would end at once. The one the program gave is let go: its news come no more. *)
fn wake_dropped(p: !Plat):<!wrt> void = let
    val+ @W32_WIN(_, _, _ | _, r) = p
    val () = r.wake := the_null_ptr
in
    fold@(p)
end

fn wait_answer(p: !Plat, ending: WaitEnd):<1> [r:int | r >= ~1] int(r) =
    if stop_signal_came() then
        0
    else
        case+ ending of
        | WaitFirst() => 1
        | WaitSecond() => 1
        | WaitMessage() => 1
        | WaitNothing() => 0
        | WaitBroken() => let
                val () = wake_dropped(p)
            in
                ~1
            end

implement plat_wait(p, ms) =
    if is_ending(p) then
        0
    else let
        val waiting = events_waiting(p)
    in
        if waiting > 0 then
            waiting
        else
            wait_answer(p, waited(p, ms))
    end

(* a desktop has no news of this kind *)
implement plat_news(p) = NewsNone()

(* the keys of a desktop come one by one *)
implement plat_shows_field(p) = false

implement plat_field(p, field) = ()

implement plat_keyboard_up(p) = ()

implement plat_go_behind(p) = ()
