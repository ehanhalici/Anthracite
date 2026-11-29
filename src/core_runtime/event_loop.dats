#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "airlock.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "flag.sats"
staload "core_platform/platform.sats"
staload "core_platform/input.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "ui_workspace/application/ui.sats"
staload "core_runtime/event_loop.sats"
staload "core_runtime/text_engine_startup.sats"
staload "core_runtime/event_repaint.sats"
staload "core_runtime/frame_trace.sats"
staload "core_runtime/performance.sats"

fun damage(a: !App, ev: !Event): Repaint = let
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

(* The window effects of an event: the input method on a key, the stop on a close
   or a termination signal, the new size on a resize (ingress proved it positive). *)
fun plat_effects(p: !Plat, ev: !Event): void =
    case+ ev of
    | EvKey(_) => plat_ensure_im(p)
    | EvText(_, _) => plat_ensure_im(p)
    | EvClose() => plat_stop(p)
    | EvSignalExit() => plat_stop(p)
    | EvResize(w, h) => plat_set_wh(p, w, h)
    | EvNone() => ()
    | EvExpose() => ()
    | EvButton(_, _) => ()
    | EvMotion(_) => ()
    | EvWheel(_) => ()
    | EvSelRequest(_) => ()
    | EvPaste(_) => ()
    | EvSelLost() => ()
    | EvRejected(_) => ()

fun is_rejected(ev: !Event): bool =
    case+ ev of
    | EvRejected(_) => true
    | EvNone() => false
    | EvClose() => false
    | EvExpose() => false
    | EvResize(_, _) => false
    | EvKey(_) => false
    | EvText(_, _) => false
    | EvButton(_, _) => false
    | EvMotion(_) => false
    | EvWheel(_) => false
    | EvSelRequest(_) => false
    | EvPaste(_) => false
    | EvSelLost() => false
    | EvSignalExit() => false

(* A rejected event was logged by ingress when it was read; the loop drops it. *)
fun dispatch(pf: !Ingress | p: !Plat, a: !App, f: !Font, r: !Rend, ev: Event): Repaint = let
    var w: int = 0
    var h: int = 0
    val () = platform_dimensions(p, w, h)
    val changed = damage(a, ev)
    val () = plat_effects(p, ev)
in
    if is_rejected(ev) then let
        val () = ingress_event_free(ev)
    in
        changed
    end else let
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
): Repaint =
    if batch_left = 0 then
        dirty
    else let
        val pending = plat_pending(p)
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

fun drain(pf: !Ingress | p: !Plat, a: !App, f: !Font, r: !Rend): Repaint = let
    val t0 = performance_mark(rend_clock(r))
    val dirty = drain_batch(pf | EVENT_DRAIN_BATCH_LIMIT, p, a, f, r, RepaintClean())
    val () = performance_mark_end(rend_clock(r), PERF_PHASE_EVENT_DISPATCH, t0)
in
    dirty
end

(* trace: the switch ANTHRACITE_TRACE_FRAMES, read once when the loop starts. *)
fun frame_present(pf: !Ingress | p: !Plat, a: !App, f: !Font, r: !Rend, trace: bool): void = let
    val started = ingress_now(pf | )
    val pf0 = performance_mark(rend_clock(r))
    var w: int = 0
    var h: int = 0
    val () = platform_dimensions(p, w, h)
    val () = rend_begin(r, w, h)
    val () = app_draw(pf | a, f, r, w, h)
    val () = rend_flush(r)
    val ps0 = performance_mark(rend_clock(r))
    val () = plat_swap(p)
    val () = performance_mark_end(rend_clock(r), PERF_PHASE_PLAT_SWAP, ps0)
    val () = performance_mark_end(rend_clock(r), PERF_PHASE_FRAME_TOTAL, pf0)
in
    frame_trace(trace, started, ingress_now(pf | ))
end

fun frame_draw_if_needed(
    pf: !Ingress | p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    dirty: Repaint,
    trace: bool
): void =
    if app_work_pending(pf | a) then
        frame_present(pf | p, a, f, r, trace)
    else
        case+ dirty of
        | RepaintClean() => ()
        | RepaintNeeded() => frame_present(pf | p, a, f, r, trace)

(* plat_wait: events ready (>= 0) or a failed poll (< 0); a failure is logged,
   the loop then simply re-checks the pending events on its next turn. *)
fun wait_logged(p: !Plat, ms: int): void = let
    val ready = plat_wait(p, ms)
in
    if ready < 0 then
        println!("event=plat_wait status=failed result=", ready)
    else
        ()
end

fun frame_draw(
    pf: !Ingress | p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    loaded: bool,
    dirty: Repaint,
    trace: bool
): bool = let
    val loaded2 =
        if not(loaded) then
            workspace_font_start(pf | f)
        else
            loaded
    val () = frame_draw_if_needed(pf | p, a, f, r, dirty, trace)
    val () = wait_logged(
        p,
        if app_work_pending(pf | a) then
            0
        else
            app_idle_wait(pf | a)
    )
in
    loaded2
end

(* The session loop runs until the window closes; it is the one place a frame
   budget would be wrong: 2^28 frames is days of input events (BUG-038). It is
   a tail call, so it compiles to a jump and uses no stack per frame. *)
fun frame_loop(
    pf: !Ingress | p: !Plat,
    a: !App,
    f: !Font,
    r: !Rend,
    loaded: bool,
    trace: bool
): void =
    if is_off(plat_running(p)) then
        ()
    else let
        (* other programs' changes first: an edit that follows them starts from what they wrote *)
        val external = app_external_poll(pf | a)
        val drained = drain(pf | p, a, f, r)
        (* what handling them wrote (a save, an unsaved copy) shows in this frame *)
        val written = app_external_poll(pf | a)
        val dirty = (
            if external orelse written then
                repaint_merge(drained, RepaintNeeded())
            else
                drained
        ): Repaint
    in
        if is_off(plat_running(p)) then
            ()
        else
            frame_loop(pf | p, a, f, r, frame_draw(pf | p, a, f, r, loaded, dirty, trace), trace)
    end

fun first_frame(pf: !Ingress | p: !Plat, a: !App, f: !Font, r: !Rend, trace: bool): void = let
    val () = frame_present(pf | p, a, f, r, trace)
    val () = println!("event=workspace_frame status=presented")
in
    wait_logged(
        p,
        if app_work_pending(pf | a) then
            0
        else
            app_idle_wait(pf | a)
    )
end

implement event_loop_run(pf | p, a, f, r, loaded) = let
    val initial = drain(pf | p, a, f, r)
    (* The frame trace switch is read once, here: an unset one is off. *)
    val trace =
        ingress_env_switch(pf | "ANTHRACITE_TRACE_FRAMES", app_trace_frames(a), "trace_frames_off")
in
    if is_off(plat_running(p)) then
        ()
    else let
        val ready =
            if loaded then
                loaded
            else
                workspace_font_start(pf | f)
        val () = plat_also_wake(p, app_watch_fd(a))
        val () = first_frame(pf | p, a, f, r, trace)
    in
        frame_loop(pf | p, a, f, r, ready, trace)
    end
end
