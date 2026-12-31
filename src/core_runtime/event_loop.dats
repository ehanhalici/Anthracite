#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "flag.sats"
staload "win/win.sats"
staload "win/input.sats"
staload "foundation/instant.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "data_font/resources/font.sats"
staload "core_runtime/work_publish.sats"
staload "ui_workspace/application/ui.sats"
staload "core_runtime/platform_wait.sats"
staload "core_runtime/event_loop.sats"
staload "core_runtime/event_repaint.sats"
staload "core_runtime/frame_trace.sats"
staload "core_runtime/performance.sats"

fn damage(a: !App, ev: !DeliveredEvent):<1> Repaint = let
    val k = ingress_event_kind(ev)
in
    if is_kind_ev(k, KindMotion) then
        if app_motion_changes(a, ev) then
            RepaintNeeded()
        else
            RepaintClean()
    else
        event_repaint(k)
end

(* Where an event goes after its window effect: on to the application, or nowhere; the
   index is the event's (EventOf): only a delivered event reaches the application. *)
datatype EventRoute(bool) =
    | RouteDelivered(true)
    | RouteDropped(false)

(* The window effects of an event: the input method on a key, the stop on a close
   or a termination signal, the new size on a resize (ingress proved it positive). A
   rejected event was logged by ingress when it was read; the loop drops it. *)
fn plat_route{d:bool}(p: !Plat, ev: !EventOf(d)):<1> EventRoute(d) =
    case+ ev of
    | EvKey(_) => let
            val () = plat_ensure_im(p)
        in
            RouteDelivered()
        end
    | EvText(_, _) => let
            val () = plat_ensure_im(p)
        in
            RouteDelivered()
        end
    | EvClose() => let
            val () = plat_stop(p)
        in
            RouteDelivered()
        end
    | EvSignalExit() => let
            val () = plat_stop(p)
        in
            RouteDelivered()
        end
    | EvResize(w, h) => let
            val () = plat_set_wh(p, w, h)
        in
            RouteDelivered()
        end
    | EvNone() => RouteDelivered()
    | EvExpose() => RouteDelivered()
    | EvButton(_, _) => RouteDelivered()
    | EvMotion(_) => RouteDelivered()
    | EvWheel(_) => RouteDelivered()
    | EvSelRequest(_) => RouteDelivered()
    | EvPaste(_) => RouteDelivered()
    | EvSelLost() => RouteDelivered()
    | EvSystem(_) => RouteDelivered()
    | EvRejected(_) => RouteDropped()

(* A dropped event changes nothing on the screen (event_repaint of KindNone, its kind). *)
fn dispatch{d:bool}(
    pf: !Ingress | p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    ev: EventOf(d)
):<1> Repaint = let
    val @(w, h) = platform_dimensions(p)
in
    case+ plat_route(p, ev) of
    | RouteDropped() => let
            val () = ingress_event_free(ev)
        in
            RepaintClean()
        end
    | RouteDelivered() => let
            val changed = damage(a, ev)
            val () = app_event(pf | a, p, f, r, ev, w, h)
        in
            changed
        end
end

fun drain_batch{batch:nat} .<batch>. (
    pf: !Ingress | batch_left: int(batch),
    p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    dirty: Repaint
):<1> Repaint =
    if batch_left = 0 then
        dirty
    else let
        val pending = ingress_pending(pf | p)
    in
        if not(event_batch_has_budget(batch_left, pending)) then
            dirty
        else let
            val changed = dispatch(pf | p, a, f, r, ingress_next_event(pf | p))
        in
            if is_off(plat_running(p)) then
                dirty
            else
                drain_batch(pf | batch_left - 1, p, a, f, r, repaint_merge(dirty, changed))
        end
    end

fn drain(pf: !Ingress | p: !Plat, a: !App, f: !Font, r: !Rend):<1> Repaint = let
    val t0 = performance_mark()
    val dirty = drain_batch(pf | EVENT_DRAIN_BATCH_LIMIT, p, a, f, r, RepaintClean())
    val () = performance_mark_end(PERF_PHASE_EVENT_DISPATCH, t0)
    (* the work the events counted on f, in the counters before the frame draws *)
    val () = font_work_publish(f)
in
    dirty
end

(* A frame drawn with textures that are gone has to be drawn again. *)
fn frame_owed(a: !App, f: !Font, presented: Presented):<1> Repaint =
    case+ presented of
    | PresentedWell() => RepaintClean()
    | PresentedAnew() => let
            val () = app_textures_gone(a, f)
        in
            RepaintNeeded()
        end

(* Whether another frame has to follow whatever happens. trace: the switch ANTHRACITE_TRACE_FRAMES, read once when the
   loop starts. *)
fn frame_present(
    pf: !Ingress | p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    trace: Toggle
):<1> Repaint = let
    val started = ingress_now(pf | )
    val pf0 = performance_mark()
    val @(w, h) = platform_dimensions(p)
    val fit = plat_fit(p)
    val () = rend_fit(r, fit)
    val () = font_set_density(f, fit.density)
    val () = rend_begin(r, w, h)
    val () = app_draw(pf | a, f, r, w, h)
    val () = rend_flush(r)
    val ps0 = performance_mark()
    val presented = rend_present(r, p)
    val () = performance_mark_end(PERF_PHASE_PLAT_SWAP, ps0)
    val () = performance_mark_end(PERF_PHASE_FRAME_TOTAL, pf0)
    val () = font_work_publish(f)
    val () = frame_trace(trace, started, ingress_now(pf | ))
in
    frame_owed(a, f, presented)
end

fn frame_draw_if_needed(
    pf: !Ingress | p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    dirty: Repaint,
    trace: Toggle
):<1> Repaint =
    if app_work_pending(pf | a) then
        frame_present(pf | p, a, f, r, trace)
    else
        case+ dirty of
        | RepaintClean() => RepaintClean()
        | RepaintNeeded() => frame_present(pf | p, a, f, r, trace)

(* Waits for the next event, or not when there is work, or a frame owed; which it gives back. *)
fn frame_rest(pf: !Ingress | p: !Plat, a: !App, owed: Repaint):<1> Repaint = let
    val () = platform_wait_logged(
        pf | p,
        (
            case+ owed of
            | RepaintNeeded() => 0
            | RepaintClean() =>
                if app_work_pending(pf | a) then
                    0
                else
                    app_idle_wait(pf | a)
        ): WaitMs
    )
in
    owed
end

fn frame_draw(
    pf: !Ingress | p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    dirty: Repaint,
    trace: Toggle
):<1> Repaint = frame_rest(pf | p, a, frame_draw_if_needed(pf | p, a, f, r, dirty, trace))

(* The session loop runs until the window closes; it is the one place a frame
   budget would be wrong: 2^28 frames is days of input events (BUG-038). It is
   a tail call, so it compiles to a jump and uses no stack per frame. *)
fun frame_loop(
    pf: !Ingress | p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    owed: Repaint,
    trace: Toggle
):<1> void =
    if is_off(plat_running(p)) then
        ()
    else let
        (* other programs' changes first: an edit that follows them starts from what they wrote *)
        val external = app_external_poll(pf | a)
        val drained = repaint_merge(owed, drain(pf | p, a, f, r))
        (* what handling them wrote (a save, an unsaved copy) shows in this frame *)
        val written = app_external_poll(pf | a)
        val dirty = (
            if external orelse written then
                repaint_merge(drained, RepaintNeeded())
            else
                drained
        ): Repaint
        val () =
            if plat_shows_field(p) then
                app_field_show(a, p)
            else
                ()
    in
        if is_off(plat_running(p)) then
            ()
        else let
            val owed = frame_draw(pf | p, a, f, r, dirty, trace)
        in
            frame_loop(pf | p, a, f, r, owed, trace)
        end
    end

fn first_frame(
    pf: !Ingress | p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    trace: Toggle
):<1> Repaint = let
    val owed = frame_present(pf | p, a, f, r, trace)
    val () = println!("event=workspace_frame status=presented")
in
    frame_rest(pf | p, a, owed)
end

implement event_loop_run(pf | p, a, f, r) = let
    val initial = drain(pf | p, a, f, r)
    (* The frame trace switch is read once, here: an unset one is off. *)
    val trace = toggle_of(ingress_env_switch(
        pf | "ANTHRACITE_TRACE_FRAMES",
        app_trace_frames(a),
        "trace_frames_off"
    ))
in
    if is_off(plat_running(p)) then
        ()
    else let
        val () = plat_also_wake(p, app_watch_wake(a))
        val owed = first_frame(pf | p, a, f, r, trace)
    in
        frame_loop(pf | p, a, f, r, owed, trace)
    end
end
