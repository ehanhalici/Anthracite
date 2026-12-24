(* The X11 window: win/win.sats and win/win_events.sats over Xlib. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "flag.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win_x11/win_state.sats"
staload "win_x11/x11.sats"
staload "win_x11/x11_decode.sats"
staload "win_x11/x11_surface.sats"
staload "os/process.sats"
staload "os/answers.sats"
staload "os_posix/descriptor.sats"
staload "os/stop_signal.sats"
staload "foundation/pixel.sats"
staload "airlock.sats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "foundation/arith.sats"

(* The gates of the numbers X11 and poll(2) answer: each int is read where it is answered (int_word),
   once, where it enters typed code, and the gate states the range the caller's face needs. A value
   outside that range is a broken producer, logged as event=int_range (os/answers.sats) and answered
   with the nearest value inside it. *)

(* The int status of an Xlib call that has no outcome to act on (XDestroyWindow, XFree, XFlush,
   XCloseDisplay and the like answer success; a failed request arrives through the error handler,
   x_err_install): consumed here, by name. *)
fn x_done{v:int}(
    status: int(v)
):<> void = (* no outcome in the status: errors arrive by the handler *) seen_int(status)

(* 0 <= v. *)
fn x_count{v:int}(site: string, v: int(v)):<1> [r:nat] int(r) =
    if v >= 0 then
        v
    else let
        val () = int_range_rejected{0,I32_MAX}(site, v)
    in
        0
    end

(* 0 <= v <= k. *)
fn x_count_upto{k:nat}{v:int}(site: string, v: int(v), k: int(k)):<1> [r:nat | r <= k] int(r) = let
    val i = x_count(site, v)
in
    if i <= k then
        i
    else let
        val () = int_range_rejected{0,k}(site, i)
    in
        k
    end
end

(* ~1 <= v: the failure sentinel ~1 or a natural count. *)
fn x_poll_ready{v:int}(v: int(v)):<1> [r:int | r >= ~1] int(r) =
    if v >= ~1 then
        v
    else let
        val () = int_range_rejected{~1,I32_MAX}("plat_wait", v)
    in
        ~1
    end

(* A descriptor Xlib or the kernel answered; every negative word is none, ~1. *)
fn descriptor{v:int}(v: int(v)):<> FdRead = if v >= 0 then v else ~1

implement event_of(ev) = let
    val n = ev_kind(ev)
in
    if n = EV_CLOSE then
        KindClose
    else if n = EV_RESIZE then
        KindResize
    else if n = EV_EXPOSE then
        KindExpose
    else if n = EV_KEY then
        KindKey
    else if n = EV_DOWN then
        KindDown
    else if n = EV_UP then
        KindUp
    else if n = EV_MOTION then
        KindMotion
    else if n = EV_WHEEL then
        KindWheel
    else if n = EV_SEL_REQ then
        KindSelReq
    else if n = EV_SEL_NOTIFY then
        KindSelNotify
    else if n = EV_SEL_CLEAR then
        KindSelClear
    else
        KindNone
end

fn zuli():<> ulint = g0int2uint_int_ulint(0)

fn ask_none():<> SelectionAsk =
    @{requestor = zuli(), selection = zuli(), target = zuli(), property = zuli(), time = zuli()}

fn plat_over(dpy: ptr, win: ulint, surface: Surface, wm: ulint):<1> Plat = let
    val clip = x_intern(dpy, "CLIPBOARD", 0)
    val prim = x_intern(dpy, "PRIMARY", 0)
    val utf8 = x_intern(dpy, "UTF8_STRING", 0)
    val targets = x_intern(dpy, "TARGETS", 0)
    val prop = x_intern(dpy, "ANTHRACITE_SEL", 0)
    val png = x_intern(dpy, "image/png", 0)
    val () = x_done(int_word(x_flush(dpy)))
in
    X11_WIN(@{
        dpy = dpy,
        win = win,
        surface = surface,
        im = the_null_ptr,
        ic = the_null_ptr,
        w = PLAT_DEFAULT_W,
        h = PLAT_DEFAULT_H,
        wake = descriptor(int_word(x_fd(dpy))),
        running = On,
        wm = wm,
        clip = clip,
        prim = prim,
        utf8 = utf8,
        targets = targets,
        prop = prop,
        png = png,
        text = bufn_make(KEY_TEXT_BYTES),
        text_n = 0,
        ask = ask_none()
    })
end

(* Before there is a Plat to close. *)
fn refused(dpy: ptr):<1> PlatOpening = let
    val () = x_done(int_word(x_close(dpy)))
in
    PlatRefused(PlatNoSurface())
end

fn open_window(
    dpy: ptr,
    root: ulint,
    config: SurfaceConfig,
    visual: ptr,
    depth: VisualDepth
):<1> PlatOpening = let
    val cmap = x_create_colormap(dpy, root, visual, x_alloc_none())
    val win =
        x_create_window(dpy, root, visual, depth, 80, 60, PLAT_DEFAULT_W, PLAT_DEFAULT_H, cmap)
    val () = x_done(int_word(x_store_name(dpy, win, "Anthracite")))
    val wm = x_intern(dpy, "WM_DELETE_WINDOW", 0)
    val () = x_wm(dpy, win, wm)
    val () = x_done(int_word(x_map(dpy, win)))
    val () = x_done(int_word(x_sync(dpy, 0)))
in
    case+ surface_open(dpy, win, config) of
    | ~SurfaceReady(surface) => PlatReady(plat_over(dpy, win, surface, wm))
    | ~SurfaceRefused() => let
            val () = x_done(int_word(x_destroy(dpy, win)))
        in
            refused(dpy)
        end
end

fn open_on(dpy: ptr):<1> PlatOpening = let
    val screen = int_word(x_default_screen(dpy))
in
    case+ surface_choose(dpy, screen) of
    | ~SurfaceChosen(config, visual, depth) =>
        open_window(dpy, x_root(dpy, screen), config, visual, depth)
    | ~SurfaceNoVisual() => refused(dpy)
end

(* XOpenDisplay is retried: a loaded X server (a nested Xephyr under CI-style load) drops
   a fraction of connections before sending the setup reply (EOF/ECONNRESET), which Xlib
   reports as a plain NULL. Each failed attempt and the final rejection are logged; the
   delay grows 25 ms per attempt, so a dead display is rejected after ~0.9 s. *)
#define OPEN_ATTEMPTS 6

fun open_display{k:nat}{a:pos | k + a == OPEN_ATTEMPTS + 1} .<k>. (
    left: int(k),
    attempt: int(a)
):<1> ptr = let
    val dpy = x_open(the_null_ptr)
in
    if ptr_isnot_null(dpy) then let
        val () =
            if attempt > 1 then
                println!("event=platform_open status=retried attempts=", attempt)
            else
                ()
    in
        dpy
    end else if left = 0 then
        dpy
    else let
        val () = println!(
            "event=platform_open status=retry reason=cannot_open_display attempt=",
            attempt
        )
        val paused = pause_microseconds(25000 * attempt)
        val () =
            if paused <> 0 then
                println!("event=platform_open status=retry_no_delay reason=sleep_interrupted")
            else
                ()
    in
        open_display(left - 1, attempt + 1)
    end
end

implement plat_open() = let
    val () = x_err_install()
    val dpy = open_display(OPEN_ATTEMPTS, 1)
in
    if ptr_is_null(dpy) then let
        val () = println!(
            "event=platform_open status=rejected reason=cannot_open_display attempts=",
            OPEN_ATTEMPTS + 1
        )
    in
        PlatRefused(PlatNoDisplay())
    end else
        open_on(dpy)
end

implement plat_close(p) = let
    val+ ~X11_WIN(r) = p
    val () = surface_close(r.dpy, r.surface)
    val () = x_close_im(r.im, r.ic)
    val () = x_done(int_word(x_destroy(r.dpy, r.win)))
    val () = x_done(int_word(x_close(r.dpy)))
in
    bufn_free(r.text)
end

implement x11_connection(p) = let
    val+ X11_WIN(r) = p
in
    @(r.dpy, r.win)
end

implement platform_dimensions(p) =
    case+ p of
    | @X11_WIN(r) => let
            val size = @(r.w, r.h)
        in
            fold@(p);
            size
        end

implement plat_set_wh(p, w, h) =
    case+ p of
    | @X11_WIN(r) => let
            val () = r.w := w
            val () = r.h := h
        in
            fold@(p)
        end

implement plat_running(p) =
    case+ p of
    | @X11_WIN(r) => let
            val k = (if stop_signal_came() then Off else r.running): Toggle
        in
            fold@(p);
            k
        end

implement plat_stop(p) =
    case+ p of
    | @X11_WIN(r) => let
            val () = r.running := Off
        in
            fold@(p)
        end

implement plat_pending(p) =
    case+ p of
    | @X11_WIN(r) => let
            val n: [n:nat] int(n) = (
                if stop_signal_came() then
                    0
                else
                    x_count("plat_pending", int_word(x_pending(r.dpy)))
            )
        in
            fold@(p);
            n
        end

(* A poll a termination signal broke off is no failure. *)
fn poll_answer{v:int}(ready: int(v)):<1> [r:int | r >= ~1] int(r) =
    if stop_signal_came() then
        0
    else
        x_poll_ready(ready)

implement plat_wait(p, ms) =
    case+ p of
    | @X11_WIN(r) => let
            val () = x_done(int_word(x_flush(r.dpy)))
            val n: [r:int | r >= ~1] int(r) = (
                if stop_signal_came() then
                    0
                else if x_pending(r.dpy) > 0 then
                    1
                else
                    poll_answer(int_word(x_poll(r.wake, ms)))
            )
        in
            fold@(p);
            n
        end

(* An epoll set of the X connection and fd; its descriptor is then the one polled. The
   record's events word is EPOLLIN (1); its data is not used (the set is only polled), and
   16 zeroed bytes cover struct epoll_event on every ABI. *)
macdef EPOLL_CLOSE_ON_EXEC = 524288
macdef EPOLL_ADD = 1
macdef EPOLL_RECORD_BYTES = 16

fn epoll_add(set: Fd, fd: FdRead):<1> bool = let
    var record: Buf = buf_make(EPOLL_RECORD_BYTES)
    val () = buf_push(record, 1)
    val () = buf_extend(record, EPOLL_RECORD_BYTES - 1)
    val ok = os_epoll_ctl(set, EPOLL_ADD, fd, buf_ptr(record)) = 0
    val () = buf_free(record)
in
    ok
end

(* The descriptor of a set of both, or x_fd alone when the set cannot be made. *)
fn epoll_of(x_fd: FdRead, fd: Fd):<1> FdRead = let
    val set = descriptor(int_word(os_epoll_create(EPOLL_CLOSE_ON_EXEC)))
in
    if set < 0 then
        x_fd
    else if epoll_add(set, x_fd) andalso epoll_add(set, fd) then
        set
    else
        x_fd
end

implement plat_also_wake(p, wake) =
    case+ p of
    | @X11_WIN(r) => let
            val () =
                if wake >= 0 then
                    r.wake := epoll_of(r.wake, wake)
                else
                    ()
        in
            fold@(p)
        end

implement plat_ensure_im(p) =
    case+ p of
    | @X11_WIN(r) => let
            val need = ptr_is_null(r.ic)
            var im: ptr = r.im
            var ic: ptr = r.ic
            val () =
                if need then
                    x_open_im(r.dpy, r.win, im, ic)
                else
                    ()
            val () = r.im := im
            val () = r.ic := ic
        in
            fold@(p)
        end

fn raw_event(ev: &event):<> RawEvent =
    @{
        kind = event_of(ev),
        x = event_px_read(int_word(ev_x(ev))),
        y = event_px_read(int_word(ev_y(ev))),
        button = event_button_read(int_word(ev_button(ev))),
        mods = x11_mods_of(g0int2uint_int_uint(ev_mods(ev))),
        key = event_key_read(int_word(ev_keysym(ev))),
        letter = event_letter_read(int_word(ev_key_char(ev)))
    }

implement plat_next(p) = let
    val+ @X11_WIN(r) = p
    var ev: event
    val () = x_next(r.dpy, r.ic, r.wm, ev)
    val () =
        r.text_n := event_text_count(
            KEY_TEXT_BYTES,
            int_word(ev_text(ev, bufn_ptr(r.text), KEY_TEXT_BYTES))
        )
    val () = r.ask := @{
        requestor = ev_requestor(ev),
        selection = ev_selection(ev),
        target = ev_target(ev),
        property = ev_property(ev),
        time = ev_time(ev)
    }
    val () = fold@(p)
in
    raw_event(ev)
end

implement plat_key_text(p) = let
    val+ @X11_WIN(r) = p
    val text = r.text
    val () = r.text := bufn_make(KEY_TEXT_BYTES)
    val n = r.text_n
    val () = fold@(p)
in
    @(text, n)
end

(* The atom of a selection. *)
fn selection_atom(prim: ulint, clip: ulint, which: Selection):<> ulint =
    case+ which of
    | SelPrimary() => prim
    | SelClipboard() => clip

implement plat_own(p, which) =
    case+ p of
    | @X11_WIN(r) => let
            val sel = selection_atom(r.prim, r.clip, which)
            val () = x_sel_own(r.dpy, sel, r.win)
        in
            fold@(p)
        end

implement plat_owns(p, which) =
    case+ p of
    | @X11_WIN(r) => let
            val sel = selection_atom(r.prim, r.clip, which)
            val owner = x_sel_owner(r.dpy, sel)
            val mine = owner = r.win
        in
            fold@(p);
            mine
        end

implement plat_paste(p, which) =
    case+ p of
    | @X11_WIN(r) => let
            val sel = selection_atom(r.prim, r.clip, which)
            val () = x_sel_convert(r.dpy, r.win, sel, r.utf8, r.prop)
        in
            fold@(p)
        end

implement plat_request(p) = let
    val+ X11_WIN(r) = p
in
    X11_REQUEST(r.ask)
end

implement plat_request_drop(request) = let
    val+ ~X11_REQUEST(_) = request
in
end

implement plat_reply(p, request, data) = let
    val+ ~X11_REQUEST(ask) = request
    val+ X11_WIN(r) = p
in
    x_sel_reply(
        r.dpy,
        ask.requestor,
        ask.selection,
        ask.target,
        ask.property,
        ask.time,
        buf_ptr(data),
        buf_len(data),
        r.utf8,
        r.targets,
        r.png
    )
end

implement plat_read(p, dst, cap) = let
    val+ X11_WIN(r) = p
in
    x_count_upto(
        "plat_read",
        int_word(x_sel_read(r.dpy, r.win, r.ask.property, bufn_ptr(dst), cap)),
        cap
    )
end
