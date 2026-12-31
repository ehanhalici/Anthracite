(* The events of the X11 window (win/win_events.sats): taken from Xlib here, read by their type once, and
   told in the program's words by x11_decode.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win/system_news.sats"
staload "win/typing.sats"
staload "win_x11/win_state.sats"
staload "win_x11/x11.sats"
staload "win_x11/x11_decode.sats"
staload "win_x11/x11_surface.sats"
#include "foundation/checked_ix.hats"
#include "win_x11/x11_status.hats"

(* ---- The input method -------------------------------------------------------------- *)

#if defined(ANTHRACITE_MUSL)
#then
(* A program that is one file by itself has none: Xlib would look for its tables in a directory of the machine
   it was built on. *)
implement plat_ensure_im(p) = ()

#else
(* A context for the window in the method at im; without one the method is of no use. *)
fn context_open{m:agz}(method: XimOpen(m) | im: ptr(m), win: ulint):<!wrt> WinInput = let
    val (context | ic) = XCreateIC(
        method | im,
        XNInputStyle,
        XIMPreeditNothing lor XIMStatusNothing,
        XNClientWindow,
        win,
        the_null_ptr
    )
in
    if ptr_is_null(ic) then let
        prval None_v() = context
        val () = x_done(int_word(XCloseIM(method | im)))
    in
        InputNone()
    end else let
        prval Some_v(context) = context
    in
        InputOpen(method, context | im, ic)
    end
end

fn input_open(dpy: ptr, win: ulint):<!wrt> WinInput = let
    (* the modifiers of the environment; when it names one the locale does not have, those before it stay *)
    val _ = XSetLocaleModifiers("")
    val (method | im) = XOpenIM(dpy, the_null_ptr, the_null_ptr, the_null_ptr)
in
    if ptr_is_null(im) then let
        prval None_v() = method
    in
        InputNone()
    end else let
        prval Some_v(method) = method
    in
        context_open(method | im, win)
    end
end

implement plat_ensure_im(p) = let
    val+ @X11_WIN(r) = p
    val () = (
        case+ r.input of
        | InputOpen(_, _ | _, _) => ()
        | ~InputNone() => r.input := input_open(r.dpy, r.win)
    ): void
in
    fold@(p)
end

#endif

(* ---- Keys -------------------------------------------------------------------------- *)

(* The bytes a key types go to text: how many they are, whether the key stands for itself or belongs to a
   sequence that is not at its end, and the symbol told with it. An input method keeps its own sequences, and
   what belongs to one never comes here (plat_next). *)
fn key_typed(
    input: !WinInput,
    typing: &Typing >> _,
    key: &XKeyEvent,
    text: !BufN(KEY_TEXT_BYTES),
    symbol: &ulint >> _
):<!wrt> [n:nat | n < KEY_TEXT_BYTES] @(TypingStep, int(n)) =
    case+ input of
    | InputOpen(_, context | _, ic) => let
            var status: int
            val n = x11_text_count(int_word(Xutf8LookupString(
                context, view@(key) | ic,
                addr@(key),
                bufn_ptr(text),
                KEY_TEXT_BYTES - 1,
                symbol,
                status
            )))
        in
            @(TypingDone(), n)
        end
    | InputNone() => let
            (* the bytes are those of the locale: the symbol alone is asked for *)
            val () = x_done(int_word(XLookupString(
                key,
                bufn_ptr(text),
                KEY_TEXT_BYTES - 1,
                symbol,
                the_null_ptr
            )))
        in
            typing_key(typing, x11_symbol_of(symbol), x11_state_of(key.state), text)
        end

(* The symbol told with the text, or the key's own when there was none. *)
fn key_symbol(key: &XKeyEvent, told: ulint):<!wrt> ulint =
    if told = None then
        XLookupKeysym(key, 0)
    else
        told

implement plat_key_text(p) = let
    val+ @X11_WIN(r) = p
    val text = r.text
    val () = r.text := bufn_make(KEY_TEXT_BYTES)
    val n = r.text_n
    val () = fold@(p)
in
    @(text, n)
end

(* ---- Events ------------------------------------------------------------------------ *)

fn asked_in(e: &XSelectionRequestEvent):<> SelectionAsk =
    @{
        requestor = e.requestor,
        selection = e.selection,
        target = e.target,
        property = e.property,
        time = e.time
    }

fn told_in(e: &XSelectionEvent):<> SelectionAsk =
    @{
        requestor = e.requestor,
        selection = e.selection,
        target = e.target,
        property = e.property,
        time = e.time
    }

(* The event in the program's words. What the key of an event typed, and what a selection event names, is
   kept for the reads that follow (win/win_events.sats). *)
fn event_read(p: !Plat, event: &XEvent):<!wrt> RawEvent = let
    val+ @X11_WIN(r) = p
    val raw = (
        case+ x11_event_of(event.type) of
        | EventKeyPress() => let
                var told: ulint = None
                val @(step, typed) = key_typed(r.input, r.typing, event.xkey, r.text, told)
                val () = r.text_n := typed
            in
                case+ step of
                | TypingHeld() => x11_nothing()
                | TypingDone() => x11_key(
                        event.xkey.x,
                        event.xkey.y,
                        event.xkey.state,
                        key_symbol(event.xkey, told)
                    )
            end
        | EventButtonPress() =>
            x11_press(event.xbutton.x, event.xbutton.y, event.xbutton.state, event.xbutton.button)
        | EventButtonRelease() =>
            x11_release(event.xbutton.x, event.xbutton.y, event.xbutton.state, event.xbutton.button)
        | EventMotion() => x11_motion(event.xmotion.x, event.xmotion.y, event.xmotion.state)
        | EventConfigure() => x11_resize(event.xconfigure.width, event.xconfigure.height)
        | EventExpose() => let
                val () = surface_exposed(r.surface)
            in
                x11_expose(event.xexpose.count)
            end
        | EventClient() => x11_client(client_word(event), r.wm)
        | EventSelectionRequest() => let
                val () = r.ask := asked_in(event.xselectionrequest)
            in
                x11_selection_asked()
            end
        | EventSelectionNotify() => let
                val () = r.ask := told_in(event.xselection)
            in
                x11_selection_told()
            end
        | EventSelectionClear() => x11_selection_lost()
        | EventOther() => x11_nothing()
    ): RawEvent
    val () = fold@(p)
in
    raw
end

implement plat_next(p) = let
    val @(dpy, _) = x11_connection(p)
    var event: XEvent
    val () = x_done(int_word(XNextEvent(dpy, event)))
in
    if int_word(XFilterEvent(event, None)) <> 0 then
        x11_nothing()
    else
        event_read(p, event)
end

(* a desktop has no news of this kind *)
implement plat_news(p) = NewsNone()

(* the keys of a desktop come one by one *)
implement plat_shows_field(p) = false

implement plat_field(p, field) = ()

implement plat_keyboard_up(p) = ()

implement plat_go_behind(p) = ()
