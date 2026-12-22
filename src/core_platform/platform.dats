#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "flag.sats"
staload "core_platform/input.sats"
staload "core_platform/x11.sats"
staload "os/fs_buf.sats"
staload "core_platform/platform.sats"
staload "foundation/pixel.sats"
staload "core_platform/x11_events.sats"
staload "airlock.sats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "foundation/arith.sats"

(* The gates of the numbers X11 and poll(2) answer: each int is read where it is answered (int_word),
   once, where it enters typed code, and the gate states the range the caller's face needs. A value
   outside that range is a broken producer, logged as event=int_range (checked_ix.hats) and answered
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

datavtype Plat_ =
    PLAT of @{
        dpy = ptr,
        win = ulint,
        ctx = ptr,
        vi = ptr,
        list = ptr,
        im = ptr,
        ic = ptr,
        w = PxPos,
        h = PxPos,
        fd = FdRead,
        running = Toggle,
        wm = ulint,
        clip = ulint,
        prim = ulint,
        utf8 = ulint,
        targets = ulint,
        prop = ulint,
        png = ulint
    }

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absviewtype). Kanit disi cast veya ham C yoktur. *)
assume Plat = Plat_

fn zuli():<> ulint = x_ulint0()

fn plat_dead():<> Plat =
    PLAT(@{
        dpy = the_null_ptr,
        win = zuli(),
        ctx = the_null_ptr,
        vi = the_null_ptr,
        list = the_null_ptr,
        im = the_null_ptr,
        ic = the_null_ptr,
        w = PLAT_DEFAULT_W,
        h = PLAT_DEFAULT_H,
        fd = ~1,
        running = Off,
        wm = zuli(),
        clip = zuli(),
        prim = zuli(),
        utf8 = zuli(),
        targets = zuli(),
        prop = zuli(),
        png = zuli()
    })

fn plat_close_dead(dpy: ptr):<!wrt> Plat = let
    val () = x_done(int_word(x_close(dpy)))
in
    plat_dead()
end

fn plat_abort_ctx(dpy: ptr, win: ulint, ctx: ptr, vi: ptr, list: ptr):<1> Plat = let
    val () =
        if ptr_is_null(ctx) then
            println!("event=platform_open status=rejected reason=gl_context_create_failed")
        else
            println!("event=platform_open status=rejected reason=gl_make_current_failed")
    val () =
        if ptr_isnot_null(ctx) then
            x_destroy_ctx(dpy, ctx)
        else
            ()
    val () = x_done(int_word(x_destroy(dpy, win)))
    val () =
        if ptr_isnot_null(vi) then
            x_done(int_word(x_free(vi)))
        else
            ()
    val () =
        if ptr_isnot_null(list) then
            x_done(int_word(x_free(list)))
        else
            ()
    val () = x_done(int_word(x_close(dpy)))
in
    plat_dead()
end

fn plat_finish(dpy: ptr, win: ulint, ctx: ptr, vi: ptr, list: ptr, wm: ulint):<!ref,!wrt> Plat = let
    var im: ptr = the_null_ptr
    var ic: ptr = the_null_ptr
    val clip = x_intern(dpy, "CLIPBOARD", 0)
    val prim = x_intern(dpy, "PRIMARY", 0)
    val utf8 = x_intern(dpy, "UTF8_STRING", 0)
    val targets = x_intern(dpy, "TARGETS", 0)
    val prop = x_intern(dpy, "ANTHRACITE_SEL", 0)
    val png = x_intern(dpy, "image/png", 0)
    val () = x_done(int_word(x_flush(dpy)))
in
    PLAT(@{
        dpy = dpy,
        win = win,
        ctx = ctx,
        vi = vi,
        list = list,
        im = im,
        ic = ic,
        w = PLAT_DEFAULT_W,
        h = PLAT_DEFAULT_H,
        fd = descriptor(int_word(x_fd(dpy))),
        running = On,
        wm = wm,
        clip = clip,
        prim = prim,
        utf8 = utf8,
        targets = targets,
        prop = prop,
        png = png
    })
end

(* The bits of a pixel of the chosen visual: X visuals have at most 32. *)
stadef VISUAL_DEPTH_MAX = 32
typedef VisualDepth = natLte(VISUAL_DEPTH_MAX)

fn plat_open_window(
    dpy: ptr,
    root: ulint,
    fb: ptr,
    visual: ptr,
    vi: ptr,
    list: ptr,
    depth: VisualDepth
):<1> Plat = let
    val cmap = x_create_colormap(dpy, root, visual, x_alloc_none())
    val win =
        x_create_window(dpy, root, visual, depth, 80, 60, PLAT_DEFAULT_W, PLAT_DEFAULT_H, cmap)
    val () = x_done(int_word(x_store_name(dpy, win, "Anthracite")))
    val wm = x_intern(dpy, "WM_DELETE_WINDOW", 0)
    val () = x_wm(dpy, win, wm)
    val () = x_done(int_word(x_map(dpy, win)))
    val () = x_done(int_word(x_sync(dpy, 0)))
    val ctx = x_create_ctx(dpy, fb)
    val made = x_make_current(dpy, win, ctx)
in
    if made = 0 orelse ptr_is_null(ctx) then
        plat_abort_ctx(dpy, win, ctx, vi, list)
    else
        plat_finish(dpy, win, ctx, vi, list, wm)
end

fn plat_open_display(dpy: ptr):<1> Plat = let
    val screen = x_default_screen(dpy)
    val root = x_root(dpy, screen)
    var fb: ptr = the_null_ptr
    var visual: ptr = the_null_ptr
    var vi: ptr = the_null_ptr
    var list: ptr = the_null_ptr
    var depth: int = 0
    val chose = x_choose_fb(dpy, screen, fb, visual, vi, list, depth)
in
    if chose = 0 then
        plat_close_dead(dpy)
    else
        plat_open_window(
            dpy,
            root,
            fb,
            visual,
            vi,
            list,
            x_count_upto("visual_depth", int_word(depth), 32)
        )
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
    val () = x_install_signals()
    val () = x_err_install()
    val dpy = open_display(OPEN_ATTEMPTS, 1)
in
    if ptr_is_null(dpy) then let
        val () = println!(
            "event=platform_open status=rejected reason=cannot_open_display attempts=",
            OPEN_ATTEMPTS + 1
        )
    in
        plat_dead()
    end else
        plat_open_display(dpy)
end

implement plat_close(p) = let
    val+ ~PLAT(r) = p
in
    if ptr_is_null(r.dpy) then
        ()
    else let
        val () = x_done(int_word(x_make_current_drop(r.dpy, zuli(), the_null_ptr)))
        val () = x_close_im(r.im, r.ic)
        val () = x_destroy_ctx(r.dpy, r.ctx)
        val () = x_done(int_word(x_destroy(r.dpy, r.win)))
        val () =
            if ptr_isnot_null(r.vi) then
                x_done(int_word(x_free(r.vi)))
            else
                ()
        val () =
            if ptr_isnot_null(r.list) then
                x_done(int_word(x_free(r.list)))
            else
                ()
        val () = x_done(int_word(x_close(r.dpy)))
    in
        ()
    end
end

implement plat_ok(p) =
    case+ p of
    | @PLAT(r) => let
            val k = not(ptr_is_null(r.dpy))
        in
            fold@(p);
            k
        end

implement platform_dimensions(p) =
    case+ p of
    | @PLAT(r) => let
            val size = @(r.w, r.h)
        in
            fold@(p);
            size
        end

implement plat_set_wh(p, w, h) =
    case+ p of
    | @PLAT(r) => let
            val () = r.w := w
            val () = r.h := h
        in
            fold@(p)
        end

implement plat_running(p) =
    case+ p of
    | @PLAT(r) => let
            val k = (if x_sig_exit() = 1 then Off else r.running): Toggle
        in
            fold@(p);
            k
        end

implement plat_stop(p) =
    case+ p of
    | @PLAT(r) => let
            val () = r.running := Off
        in
            fold@(p)
        end

implement plat_pending(p) =
    case+ p of
    | @PLAT(r) => let
            val n: [n:nat] int(n) = (
                if x_sig_exit() = 1 then
                    0
                else
                    x_count("plat_pending", int_word(x_pending(r.dpy)))
            )
        in
            fold@(p);
            n
        end

implement plat_wait(p, ms) =
    case+ p of
    | @PLAT(r) => let
            val () = x_done(int_word(x_flush(r.dpy)))
            val n: [r:int | r >= ~1] int(r) = (
                if x_sig_exit() = 1 then
                    0
                else if x_pending(r.dpy) > 0 then
                    1
                else
                    x_poll_ready(int_word(x_poll(r.fd, ms)))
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

implement plat_also_wake(p, fd) =
    case+ p of
    | @PLAT(r) => let
            val () = if fd >= 0 then r.fd := epoll_of(r.fd, fd) else ()
        in
            fold@(p)
        end

implement plat_ensure_im(p) =
    case+ p of
    | @PLAT(r) => let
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

implement plat_next(p, ev) =
    case+ p of
    | @PLAT(r) => let
            val () = x_next(r.dpy, r.ic, r.wm, ev)
        in
            fold@(p)
        end

implement plat_swap(p) =
    case+ p of
    | @PLAT(r) => let
            val () = x_swap(r.dpy, r.win)
        in
            fold@(p)
        end

(* The atom of a selection. *)
fn selection_atom(prim: ulint, clip: ulint, which: Selection):<> ulint =
    case+ which of
    | SelPrimary() => prim
    | SelClipboard() => clip

implement plat_own(p, which) =
    case+ p of
    | @PLAT(r) => let
            val sel = selection_atom(r.prim, r.clip, which)
            val () = x_sel_own(r.dpy, sel, r.win)
        in
            fold@(p)
        end

implement plat_owns(p, which) =
    case+ p of
    | @PLAT(r) => let
            val sel = selection_atom(r.prim, r.clip, which)
            val owner = x_sel_owner(r.dpy, sel)
            val mine = owner = r.win
        in
            fold@(p);
            mine
        end

implement plat_paste(p, which) =
    case+ p of
    | @PLAT(r) => let
            val sel = selection_atom(r.prim, r.clip, which)
            val () = x_sel_convert(r.dpy, r.win, sel, r.utf8, r.prop)
        in
            fold@(p)
        end

implement plat_reply(p, ev, data) =
    case+ p of
    | @PLAT(r) => let
            val () = x_sel_reply(r.dpy, ev, buf_ptr(data), buf_len(data), r.utf8, r.targets, r.png)
        in
            fold@(p)
        end

implement plat_read(p, ev, dst, cap) =
    case+ p of
    | @PLAT(r) => let
            val n = x_count_upto(
                "plat_read",
                int_word(x_sel_read(r.dpy, r.win, ev_atom2(ev), dst, cap)),
                cap
            )
        in
            fold@(p);
            n
        end
