(* The X11 window: win/win.sats and the waiting of win/win_events.sats over Xlib. Its events are read in
   x11_input.dats, its selections in x11_clipboard.dats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "flag.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win_x11/win_state.sats"
staload "win_x11/x11.sats"
staload "win_x11/x11_selection.sats"
staload "win_x11/x11_surface.sats"
staload "os/process.sats"
staload "os/wake.sats"
staload "os/answers.sats"
staload "os_posix/descriptor.sats"
staload "os/stop_signal.sats"
staload "foundation/pixel.sats"
staload "foundation/instant.sats"
staload "airlock.sats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
#include "win_x11/x11_status.hats"
staload "foundation/arith.sats"

(* The gates of the numbers X11 and poll(2) answer: each int is read where it is answered (int_word),
   once, where it enters typed code, and the gate states the range the caller's face needs. A value
   outside that range is a broken producer, logged as event=int_range (os/answers.sats) and answered
   with the nearest value inside it. *)

(* 0 <= v. *)
fn x_count{v:int}(site: string, v: int(v)):<1> [r:nat] int(r) =
    if v >= 0 then
        v
    else let
        val () = int_range_rejected{0,I32_MAX}(site, v)
    in
        0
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

(* ---- Opening ---------------------------------------------------------------------- *)

(* The atoms of the window: those of its two selections, of the property an answer is asked into, and of
   the forms of a selection. *)
typedef WindowAtoms = @{
    clip = ulint,
    prim = ulint,
    prop = ulint,
    forms = FormAtoms
}

#define ATOM_NAMES 11

(* The atoms of the names, in their order; one the server does not give stays what it was. *)
fn atoms_named{n:nat}(
    dpy: ptr,
    names: &(@[string][n]),
    n: int(n),
    atoms: &(@[ulint][n]) >> _
):<!wrt> void = x_done(int_word(XInternAtoms(dpy, names, n, False, atoms)))

fn window_atoms(dpy: ptr):<!wrt> WindowAtoms = let
    var names = @[string] (
        "CLIPBOARD",
        "PRIMARY",
        "ANTHRACITE_SEL",
        "TARGETS",
        "TIMESTAMP",
        "UTF8_STRING",
        "TEXT",
        "text/plain",
        "text/plain;charset=utf-8",
        "text/plain;charset=UTF-8",
        "image/png"
    )
    var atoms = @[ulint][ATOM_NAMES] (None)
    val () = atoms_named(dpy, names, ATOM_NAMES, atoms)
in
    @{
        clip = atoms.[0],
        prim = atoms.[1],
        prop = atoms.[2],
        forms = @{
            targets = atoms.[3],
            timestamp = atoms.[4],
            utf8 = atoms.[5],
            latin = XA_STRING,
            text = atoms.[6],
            plain = atoms.[7],
            plain_lower = atoms.[8],
            plain_upper = atoms.[9],
            png = atoms.[10]
        }
    }
end

fn plat_over(dpy: ptr, win: ulint, surface: Surface, wm: ulint):<1> Plat = let
    val atoms = window_atoms(dpy)
    val () = x_done(int_word(XFlush(dpy)))
in
    X11_WIN(@{
        dpy = dpy,
        win = win,
        surface = surface,
        input = InputNone(),
        w = PLAT_DEFAULT_W,
        h = PLAT_DEFAULT_H,
        wake = ~1,
        running = On,
        wm = wm,
        clip = atoms.clip,
        prim = atoms.prim,
        prop = atoms.prop,
        forms = atoms.forms,
        text = bufn_make(KEY_TEXT_BYTES),
        text_n = 0,
        ask = @{
            requestor = None,
            selection = None,
            target = None,
            property = None,
            time = CurrentTime
        }
    })
end

(* Before there is a Plat to close. *)
fn refused(dpy: ptr):<1> PlatOpening = let
    val () = x_done(int_word(XCloseDisplay(dpy)))
in
    PlatRefused(PlatNoSurface())
end

(* What the window is told of. *)
fn window_events():<> uint = let
    val keys = KeyPressMask lor KeyReleaseMask
    val pointer = ButtonPressMask lor ButtonReleaseMask lor PointerMotionMask
    val window = ExposureMask lor StructureNotifyMask lor FocusChangeMask
in
    keys lor pointer lor window lor PropertyChangeMask
end

fn window_made(dpy: ptr, root: ulint, visual: ptr, depth: VisualDepth):<!wrt> ulint = let
    var attributes: XSetWindowAttributes?
    val () = attributes.background_pixmap := None
    val () = attributes.event_mask := g0uint2int_uint_lint(window_events())
    val () = attributes.colormap := XCreateColormap(dpy, root, visual, AllocNone)
in
    XCreateWindow(
        dpy,
        root,
        80,
        60,
        u_of(PLAT_DEFAULT_W),
        u_of(PLAT_DEFAULT_H),
        0u,
        depth,
        InputOutput,
        visual,
        CWColormap lor CWEventMask lor CWBackPixmap,
        attributes
    )
end

(* What the window manager is told: that the window asks before it closes (wm, the atom of
   WM_DELETE_WINDOW), the names it is matched by (i3 assign, for_window), and its smallest size. *)
fn manager_told(dpy: ptr, win: ulint, wm: ulint):<!wrt> void = let
    var protocol: ulint = wm
    val () = x_done(int_word(XSetWMProtocols(dpy, win, protocol, 1)))
    var names: XClassHint?
    val () = names.res_name := "anthracite"
    val () = names.res_class := "Anthracite"
    val () = x_done(int_word(XSetClassHint(dpy, win, names)))
    var size: XSizeHints?
    val () = size.flags := PMinSize
    val () = size.min_width := 640
    val () = size.min_height := 400
in
    XSetWMNormalHints(dpy, win, size)
end

fn open_window(
    dpy: ptr,
    root: ulint,
    config: SurfaceConfig,
    visual: ptr,
    depth: VisualDepth
):<1> PlatOpening = let
    val win = window_made(dpy, root, visual, depth)
    val () = x_done(int_word(XStoreName(dpy, win, "Anthracite")))
    val wm = XInternAtom(dpy, "WM_DELETE_WINDOW", False)
    val () = manager_told(dpy, win, wm)
    val () = x_done(int_word(XMapWindow(dpy, win)))
    val () = x_done(int_word(XSync(dpy, False)))
in
    case+ surface_open(dpy, win, config) of
    | ~SurfaceReady(surface) => PlatReady(plat_over(dpy, win, surface, wm))
    | ~SurfaceRefused() => let
            val () = x_done(int_word(XDestroyWindow(dpy, win)))
        in
            refused(dpy)
        end
end

fn open_on(dpy: ptr):<1> PlatOpening = let
    val screen = int_word(XDefaultScreen(dpy))
in
    case+ surface_choose(dpy, screen) of
    | ~SurfaceChosen(config, visual, depth) =>
        open_window(dpy, XRootWindow(dpy, screen), config, visual, depth)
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
    val dpy = XOpenDisplay(the_null_ptr)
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

(* From now on handler is told of refused requests; Xlib's own handler would end the program. As a
   parameter it is an untyped pointer in C, which takes it for the handler Xlib asks for. *)
fn errors_to(handler: (ptr, &XErrorEvent) -<fun1> int(0)):<!wrt> void = let
    (* no action: the handler before was Xlib's own *)
    val _ = XSetErrorHandler(handler)
in
end

implement plat_open() = let
    val () = errors_to(x_error_told)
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

(* ---- The end ----------------------------------------------------------------------- *)

fn input_close(input: WinInput):<!wrt> void =
    case+ input of
    | ~InputNone() => ()
    | ~InputOpen(method, context | im, ic) => let
            val () = XDestroyIC(context | ic)
        in
            x_done(int_word(XCloseIM(method | im)))
        end

implement plat_close(p) = let
    val+ ~X11_WIN(r) = p
    val () = surface_close(r.dpy, r.surface)
    val () = input_close(r.input)
    val () = x_done(int_word(XDestroyWindow(r.dpy, r.win)))
    val () = x_done(int_word(XCloseDisplay(r.dpy)))
in
    bufn_free(r.text)
end

(* ---- The state --------------------------------------------------------------------- *)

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
                    x_count("plat_pending", int_word(XPending(r.dpy)))
            )
        in
            fold@(p);
            n
        end

(* ---- Waiting ----------------------------------------------------------------------- *)

(* A poll a termination signal broke off is no failure. *)
fn poll_answer{v:int}(ready: int(v)):<1> [r:int | r >= ~1] int(r) =
    if stop_signal_came() then
        0
    else
        x_poll_ready(ready)

fn awaited{d:int}(fd: int(d)):<!wrt> PollFd = let
    var one: PollFd?
    val () = one.fd := fd
    val () = one.events := POLLIN
    val () = one.revents := 0
in
    one
end

(* Whether the descriptor of an answered poll can still come to have news: one that is closed or broken is
   told of at once by every wait from then on. *)
fn can_wake(one: &PollFd):<> bool =
    g0uint_land(g0int2uint_int_uint(one.revents), POLLERR lor POLLHUP lor POLLNVAL) = 0u

(* Sleeps on the connection and on wake (~1: on the connection alone) for at most ms: how many of them
   have news, or ~1. A wake that can have none any more is ~1 afterwards. *)
fn sleep_on{ms:int}(dpy: ptr, wake: &Wake >> _, ms: int(ms)):<1> [r:int | r >= ~1] int(r) = let
    var both = @[PollFd] (awaited(int_word(XConnectionNumber(dpy))), awaited(wake))
    val ready = int_word(os_poll(both, 2UL, ms))
    val () =
        if ready > 0 then
            if can_wake(both.[1]) then () else wake := ~1
        else
            ()
in
    poll_answer(ready)
end

implement plat_wait(p, ms) =
    case+ p of
    | @X11_WIN(r) => let
            val () = x_done(int_word(XFlush(r.dpy)))
            val n: [r:int | r >= ~1] int(r) = (
                if stop_signal_came() then
                    0
                else if XPending(r.dpy) > 0 then
                    1
                else
                    sleep_on(r.dpy, r.wake, ms)
            )
        in
            fold@(p);
            n
        end

implement plat_also_wake(p, wake) =
    case+ p of
    | @X11_WIN(r) => let
            val () = if wake >= 0 then r.wake := wake else ()
        in
            fold@(p)
        end
