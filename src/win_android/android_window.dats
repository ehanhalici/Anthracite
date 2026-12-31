(* The Android window: win/win.sats and the events of win/win_events.sats over the messages of the Java side
   (win_android/android_link.sats). The program runs on a thread of its own, and only that one comes here. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "flag.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "os/stop_signal.sats"
staload "os/wake.sats"
staload "os/process.sats"
staload "os_posix/wait.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/event_ring.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win/system_news.sats"
staload "win/touch.sats"
staload "os_android/java_side.sats"
staload "win_android/android_link.sats"
staload "win_android/android_message.sats"
staload "win_android/android_surface.sats"
staload "win_android/native_window.sats"
staload "win_android/win_state.sats"

(* ---- Opening ---- *)

#define RING_ROOM 64

fn selection_none():<> SelectionPlace = @{owned = false, due = false, paste = false}

fn plat_over(
    link: AndroidLink,
    surface: Surface,
    ring: EventRing,
    fit: ScreenFit,
    rules: TouchRules
):<1> Plat =
    ANDROID_WIN(@{
        link = link,
        surface = surface,
        ring = ring,
        w = fitted_side(fit.w, fit.density),
        h = fitted_side(fit.h, fit.density),
        fit = fit,
        wake = ~1,
        running = On,
        ended = false,
        clipboard = selection_none(),
        primary = selection_none(),
        told = OfClipboard(),
        pasted = None_vt(),
        news = NewsNone(),
        touch = touch_rest(),
        rules = rules,
        text = bufn_make(KEY_TEXT_BYTES),
        text_n = 0
    })

(* The text that comes with an event, when one does. *)
fn text_of(event: WindowEvent):<1> Option_vt(Buf) = let
    val n = event_text_bytes(event)
in
    if n > 0 then java_brought(n) else None_vt()
end

(* An event nobody takes: its text goes with it, or the next one would get it. *)
fn event_let_go(event: WindowEvent):<1> void = system_news_free(news_of(event, text_of(event)))

fn event_put(ring: !EventRing >> _, event: WindowEvent):<1> void =
    case+ ring_push(ring, event) of
    | RingHas() => ()
    | RingFull() => let
            val () = println!("event=android_event status=dropped reason=too_many_wait")
        in
            event_let_go(event)
        end

(* Before the first window there is nothing to touch, but the system has news then too: it may have ended the program behind
   the window that chooses a folder, and starts it anew with the answer. *)
fn early_event(ring: !EventRing >> _, event: WindowEvent):<1> void =
    if is_kind_ev(event.kind, KindSystem()) then
        event_put(ring, event)
    else
        event_let_go(event)

datavtype FirstWindow =
    | {l:agz} FirstWindow of (WindowHeld(l) | ptr(l), ScreenFit)
    (* logged *)
    | FirstNone of ()

fn none_came(reason: string):<1> FirstWindow = let
    val () = println!("event=platform_open status=rejected reason=", reason)
in
    FirstNone()
end

(* Messages, and ends of a wait, before the first window: far more than Java sends. *)
#define FIRST_TRIES 4096

(* The program starts before its window is there. What is told of a window before it is of one nobody saw. *)
fun first_window{k:nat} .<k>. (
    link: !AndroidLink,
    ring: !EventRing >> _,
    tries: int(k)
):<1> FirstWindow =
    if tries = 0 then
        none_came("no_android_window")
    else if stop_signal_came() then
        none_came("asked_to_end")
    else
        case+ link_next(link) of
        | ~NewsEnd() => none_came("android_side_gone")
        | ~NewsNothing() => let
                var wake: Wake = ~1
                (* what ended the wait is seen in what waits then *)
                val _ = descriptors_wait(link_listens(link), wake, ~1)
            in
                first_window(link, ring, tries - 1)
            end
        | ~NewsTold(told) => (
                case+ told of
                | ~ToldSurface(fit) => (
                        case+ link_window(link) of
                        | ~WindowTaken(held | window) => FirstWindow(held | window, fit)
                        | ~WindowMissing() => first_window(link, ring, tries - 1)
                    )
                | ~ToldSurfaceGone() => let
                        val () = link_let_go(link)
                    in
                        first_window(link, ring, tries - 1)
                    end
                | ~ToldEvent(event) => let
                        val () = early_event(ring, event)
                    in
                        first_window(link, ring, tries - 1)
                    end
                | ~ToldKey(_, _) => first_window(link, ring, tries - 1)
                | ~ToldTouch(_) => first_window(link, ring, tries - 1)
                | ~ToldRules(_) => first_window(link, ring, tries - 1)
                | ~ToldNonsense() => first_window(link, ring, tries - 1)
            )

implement plat_open() = let
    (* what is offered to other programs goes into sockets they read *)
    val () = broken_pipe_watch()
in
    case+ link_open() of
    | ~LinkRefused() => PlatRefused(PlatNoDisplay())
    | ~LinkReady(link) => let
            val ring = ring_make(RING_ROOM)
        in
            case+ first_window(link, ring, FIRST_TRIES) of
            | ~FirstNone() => let
                    val () = ring_free(ring)
                    val () = link_close(link)
                in
                    PlatRefused(PlatNoDisplay())
                end
            | ~FirstWindow(held | window, fit) => (
                    case+ surface_open(held | window) of
                    | ~SurfaceReady(surface) =>
                        PlatReady(plat_over(link, surface, ring, fit, touch_rules()))
                    | ~SurfaceRefused() => let
                            val () = ring_free(ring)
                            val () = link_close(link)
                        in
                            PlatRefused(PlatNoSurface())
                        end
                )
        end
end

fn pasted_dropped(pasted: Option_vt(Buf)):<!ntm,!ref,!wrt> void =
    case+ pasted of
    | ~None_vt() => ()
    | ~Some_vt(text) => buf_free(text)

implement plat_close(p) = let
    val+ ~ANDROID_WIN(r) = p
    val () = surface_close(r.surface)
    val () = link_close(r.link)
    val () = ring_free(r.ring)
    val () = pasted_dropped(r.pasted)
    val () = system_news_free(r.news)
in
    bufn_free(r.text)
end

(* ---- The state ---- *)

implement platform_dimensions(p) = let
    val+ @ANDROID_WIN(r) = p
    val size = @(r.w, r.h)
    val () = fold@(p)
in
    size
end

implement plat_fit(p) = let
    val+ @ANDROID_WIN(r) = p
    val fit = r.fit
    val () = fold@(p)
in
    fit
end

implement plat_set_wh(p, w, h) = let
    val+ @ANDROID_WIN(r) = p
    val () = r.w := w
    val () = r.h := h
in
    fold@(p)
end

implement plat_running(p) = let
    val+ @ANDROID_WIN(r) = p
    val running = if r.ended then Off else r.running
    val () = fold@(p)
in
    if stop_signal_came() then Off else running
end

implement plat_stop(p) = let
    val+ @ANDROID_WIN(r) = p
    val () = r.running := Off
in
    fold@(p)
end

(* the frames lie in memory of the graphics card *)
implement plat_frame_bytes(p) = 0

(* the keyboard on the screen is Java's *)
implement plat_ensure_im(p) = ()

implement plat_also_wake(p, wake) = let
    val+ @ANDROID_WIN(r) = p
    val () = if wake >= 0 then r.wake := wake else ()
in
    fold@(p)
end

(* ---- Messages ---- *)

(* The window is there: the frame is drawn for it anew, whatever size the one before had. *)
fn surface_told(p: !Plat, fit: ScreenFit):<1> void = let
    val+ @ANDROID_WIN(r) = p
in
    case+ link_window(r.link) of
    | ~WindowMissing() => let
            val () = println!("event=android_window status=missing")
        in
            fold@(p)
        end
    | ~WindowTaken(held | window) => let
            val () = surface_shown(held | r.surface, window)
            val () = r.fit := fit
            val size = @{
                kind = KindResize(),
                x = fitted_side(fit.w, fit.density),
                y = fitted_side(fit.h, fit.density),
                button = ReadNoButton(),
                mods = @{ctrl = false, shift = false, alt = false},
                key = 0,
                letter = 0
            }: WindowEvent
            val () = event_put(r.ring, size)
            val () = event_put(r.ring, event_bare(KindExpose()))
        in
            fold@(p)
        end
end

(* ---- The fingers ---- *)

fn pointer_event(kind: EvKind, button: ButtonRead, x: Px, y: Px):<> WindowEvent =
    @{
        kind = kind,
        x = x,
        y = y,
        button = button,
        mods = @{ctrl = false, shift = false, alt = false},
        key = 0,
        letter = 0
    }

(* A short touch is a mouse that comes, presses and goes: under a finger that left nothing stays marked. *)
fn tap_put(ring: !EventRing >> _, x: Px, y: Px):<1> void = let
    val () = event_put(ring, pointer_event(KindMotion(), ReadNoButton(), x, y))
    val () = event_put(ring, pointer_event(KindDown(), ReadLeft(), x, y))
    val () = event_put(ring, pointer_event(KindUp(), ReadLeft(), x, y))
in
    event_put(ring, pointer_event(KindMotion(), ReadNoButton(), ~1, ~1))
end

fn gesture_put(ring: !EventRing >> _, gesture: Gesture):<1> void =
    case+ gesture.kind of
    | GestureNone() => ()
    | GestureTap() => tap_put(ring, gesture.x, gesture.y)
    | GestureHold() => event_put(ring, gesture_event(gesture))
    | GesturePull() => event_put(ring, gesture_event(gesture))
    | GesturePulled() => event_put(ring, gesture_event(gesture))
    | GestureLeft() => event_put(ring, gesture_event(gesture))
    | GestureWider() => event_put(ring, gesture_event(gesture))
    | GestureCloser() => event_put(ring, gesture_event(gesture))

fn touch_done(p: !Plat, touch: Touch):<1> void = let
    val+ @ANDROID_WIN(r) = p
    val gesture = touch_taken(r.touch, r.rules, touch)
    val () = gesture_put(r.ring, gesture)
in
    fold@(p)
end

(* The clock of the times Java gives: it starts anew every 2^31 milliseconds. *)
fn touch_now():<!ref> TouchTime =
    int_of_llint(llint_nmod(llint_ndiv(mono_ns(), 1000000LL), 2147483648LL))

(* What a finger or a glide has waited for. *)
fn touch_ticked(p: !Plat):<1> void = let
    val+ @ANDROID_WIN(r) = p
    val due = touch_due(r.touch, r.rules, 0)
    val () = fold@(p)
in
    if due < 0 then
        ()
    else
        touch_done(p, @{kind = TouchTick(), at = touch_now(), x = 0, y = 0})
end

(* A wait of ms, or until a tick is due. *)
fn wait_till_due(p: !Plat, ms: WaitMs):<!ref> WaitMs = let
    val+ @ANDROID_WIN(r) = p
    val touch = r.touch
    val rules = r.rules
    val () = fold@(p)
    val due = touch_due(touch, rules, touch_now())
in
    if due < 0 then
        ms
    else if ms < 0 then
        due
    else if ms < due then
        ms
    else
        due
end

fn told_done(p: !Plat, told: Told):<1> void =
    case+ told of
    | ~ToldSurface(fit) => surface_told(p, fit)
    | ~ToldSurfaceGone() => let
            val+ @ANDROID_WIN(r) = p
            val () = surface_hidden(r.surface)
            val () = link_let_go(r.link)
        in
            fold@(p)
        end
    | ~ToldEvent(event) => let
            val+ @ANDROID_WIN(r) = p
            val () = event_put(r.ring, event)
        in
            fold@(p)
        end
    | ~ToldKey(event, typed) => let
            val+ @ANDROID_WIN(r) = p
            val text = bufn_make(KEY_TEXT_BYTES)
            val n = typed_text(text, typed)
            val answer = ring_push_key(r.ring, event, text, n)
            val () = bufn_free(text)
            val () = fold@(p)
        in
            case+ answer of
            | RingHas() => ()
            | RingFull() => println!("event=android_event status=dropped reason=too_many_wait")
        end
    | ~ToldTouch(touch) => touch_done(p, touch)
    | ~ToldRules(rules) => let
            val+ @ANDROID_WIN(r) = p
            val () = r.rules := rules
        in
            fold@(p)
        end
    | ~ToldNonsense() => println!("event=android_message status=rejected reason=unknown")

(* How many messages are taken before the events they made are. *)
#define MESSAGES_AT_ONCE 256

fun messages_taken{k:nat} .<k>. (p: !Plat, k: int(k)):<1> void =
    if k = 0 then
        ()
    else let
        val+ @ANDROID_WIN(r) = p
        val news = (
            if r.ended then
                NewsNothing()
            else
                link_next(r.link)
        ): LinkNews
        val () = fold@(p)
    in
        case+ news of
        | ~NewsNothing() => ()
        | ~NewsEnd() => let
                val+ @ANDROID_WIN(r) = p
                val () = r.ended := true
            in
                fold@(p)
            end
        | ~NewsTold(told) => let
                val () = told_done(p, told)
            in
                messages_taken(p, k - 1)
            end
    end

(* ---- Events ---- *)

(* What a selection has to tell first; it is told once. *)
fn selection_news(s: &SelectionPlace >> _):<!wrt> EvKind =
    if s.due then let
        val () = s.due := false
    in
        KindSelReq()
    end else if s.paste then let
        val () = s.paste := false
    in
        KindSelNotify()
    end else
        KindNone()

fn has_news(s: SelectionPlace):<> bool = s.due orelse s.paste

fn is_ending(p: !Plat):<!ref> bool = let
    val+ @ANDROID_WIN(r) = p
    val ended = r.ended
    val () = fold@(p)
in
    ended orelse stop_signal_came()
end

fn events_waiting(p: !Plat):<!ref> Nat = let
    val+ @ANDROID_WIN(r) = p
    val news = has_news(r.clipboard) orelse has_news(r.primary)
    val count = ring_count(r.ring)
    val () = fold@(p)
in
    if count > 0 then count else if news then 1 else 0
end

implement plat_pending(p) = let
    val () = messages_taken(p, MESSAGES_AT_ONCE)
    val () = touch_ticked(p)
in
    if is_ending(p) then 0 else events_waiting(p)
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

(* What comes with an event is kept until it is asked for: the clipboard (plat_read), or the news (plat_news). *)
fn brought_kept(p: !Plat, event: WindowEvent):<1> void = let
    val text = text_of(event)
    val+ @ANDROID_WIN(r) = p
in
    if is_kind_ev(event.kind, KindSelNotify()) then let
        val was = r.pasted
        val () = r.pasted := text
        val () = fold@(p)
    in
        pasted_dropped(was)
    end else let
        val was = r.news
        val () = r.news := news_of(event, text)
        val () = fold@(p)
    in
        system_news_free(was)
    end
end

(* The next event there is, that of a selection first; KindNone when there is none. *)
fn event_taken(p: !Plat):<1> RawEvent = let
    val+ @ANDROID_WIN(r) = p
    val clipboard = selection_news(r.clipboard)
    val none = is_kind_ev(clipboard, KindNone())
    val news = (
        if none then
            selection_news(r.primary)
        else
            clipboard
    ): EvKind
    val () = r.told := (if none then OfPrimary() else OfClipboard())
in
    if is_kind_ev(news, KindNone()) then let
        val slot = ring_take(r.ring, r.text)
        val () = r.text_n := slot.typed
        val () = fold@(p)
        val () = brought_kept(p, slot.event)
    in
        raw_of(slot.event)
    end else let
        val () = fold@(p)
    in
        raw_of(event_bare(news))
    end
end

implement plat_next(p) =
    if plat_pending(p) > 0 then
        event_taken(p)
    else let
        (* what ended the wait is seen in what waits then *)
        val _ = plat_wait(p, ~1)
        val () = messages_taken(p, MESSAGES_AT_ONCE)
    in
        event_taken(p)
    end

implement plat_news(p) = let
    val+ @ANDROID_WIN(r) = p
    val news = r.news
    val () = r.news := NewsNone()
    val () = fold@(p)
in
    news
end

implement plat_key_text(p) = let
    val+ @ANDROID_WIN(r) = p
    val text = r.text
    val () = r.text := bufn_make(KEY_TEXT_BYTES)
    val n = r.text_n
    val () = fold@(p)
in
    @(text, n)
end

implement plat_wait(p, ms) =
    if is_ending(p) then
        0
    else let
        val waiting = events_waiting(p)
    in
        if waiting > 0 then
            waiting
        else let
            val ms = wait_till_due(p, ms)
            val+ @ANDROID_WIN(r) = p
            val ready = descriptors_wait(link_listens(r.link), r.wake, ms)
            val () = fold@(p)
        in
            ready
        end
    end
