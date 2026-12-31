(* The runner of tests/surf_cpu_wl/verify_cpu_buffers.py: a Wayland window drawn in by the processor, which does
   what the numbers on its standard input ask, two for each step (what, and with what), and tells what came of
   it in one line. The steps of the same number are those of tests/win_wl/wl_window_contracts.dats.

   1 ms    waits for news
   2 _     takes the next event; a new size is the window's from then on
   12 _    ends
   13 k    draws a frame of k rectangles and presents it; each is five numbers more: x, y, width, height and
           the colour 0xRRGGBB
   14 _    tells how many events are there
   18 _    the renderer is closed, and another one opened over the same window *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/pixel.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
#include "support/test_window.hats"

#define END 12

(* The next number of the standard input; END when there is none. *)
fn number_read(): Int = let
    var n: int?
in
    if fileref_load_int(stdin_ref, n) then let
        prval () = opt_unsome(n)
        val v = airlock_int(n)
        prval () = topize(n)
    in
        v
    end else let
        prval () = opt_unnone(n)
    in
        END
    end
end

(* A place or an extent of a rectangle: the verifier writes none outside the range. *)
fn side_read(): natLte(100000) = let
    val v = number_read()
in
    if v < 0 then
        0
    else if v > 100000 then
        100000
    else
        v
end

fun rects_drawn{k:nat} .<k>. (r: !Rend, left: int(k)): void =
    if left > 0 then let
        val x = side_read()
        val y = side_read()
        val w = side_read()
        val h = side_read()
        val color = (g0int2uint_int_uint(number_read()) << 8) lor 0xFFu
        val () = rend_rect(r, x, y, w, h, color)
    in
        rects_drawn(r, left - 1)
    end else
        ()

fn frame_drawn(p: !Plat, r: !Rend, k: Int): void = let
    val @(w, h) = platform_dimensions(p)
    val () = rend_begin(r, w, h)
    val () = if k > 0 then rects_drawn(r, k) else ()
    val () = rend_flush(r)
    val () = test_presented(r, p)
in
    println!("drawn w=", w, " h=", h)
end

fn kind_name(kind: EvKind): string =
    case+ kind of
    | KindNone() => "none"
    | KindClose() => "close"
    | KindResize() => "resize"
    | KindExpose() => "expose"
    | KindKey() => "key"
    | KindDown() => "down"
    | KindUp() => "up"
    | KindMotion() => "motion"
    | KindWheel() => "wheel"
    | KindSelReq() => "asked"
    | KindSelNotify() => "told"
    | KindSelClear() => "lost"
    | KindSystem() => "system"

fn is_resize(kind: EvKind): bool = is_kind_ev(kind, KindResize())

fn event_told(p: !Plat): void = let
    val ev = plat_next(p)
    val w = ev.x
    val h = ev.y
    val () =
        if ~is_resize(ev.kind) then
            ()
        else if w <= 0 then
            ()
        else if h > 0 then
            plat_set_wh(p, w, h)
        else
            ()
in
    println!("event=", kind_name(ev.kind), " x=", w, " y=", h)
end

fn wait_told(p: !Plat, ms: Int): void =
    if ms >= ~1 then let
        (* a line of the log can come out of the wait: it is not to stand in the middle of this one *)
        val ready = plat_wait(p, ms)
    in
        println!("ready=", ready)
    end else
        println!("ready=refused")

(* False after the last step. *)
fn step(p: !Plat, r: !Rend, what: Int, n: Int): bool = let
    val () =
        if what = 1 then
            wait_told(p, n)
        else if what = 2 then
            event_told(p)
        else if what = 13 then
            frame_drawn(p, r, n)
        else if what = 14 then let
            val pending = plat_pending(p)
        in
            println!("pending=", pending)
        end else
            println!("end=asked")
    val () = fileref_flush(stdout_ref)
in
    what = 1 orelse what = 2 orelse what = 13 orelse what = 14
end

(* The renderer is there from one step 18 to the next. *)
datavtype Drawing =
    | DrawingWith of Rend
    | DrawingRefused of ()

fn drawing_anew(p: !Plat, r: Rend): Drawing = let
    val () = rend_close(r)
in
    case+ rend_open(p) of
    | ~RendReady(r) => let
            val () = println!("renderer=another")
            val () = fileref_flush(stdout_ref)
        in
            DrawingWith(r)
        end
    | ~RendRefused(_) => DrawingRefused()
end

fun steps{k:nat} .<k>. (p: !Plat, r: Rend, left: int(k)): void =
    if left = 0 then
        rend_close(r)
    else let
        val what = number_read()
        val n = number_read()
    in
        if what = 18 then (
            case+ drawing_anew(p, r) of
            | ~DrawingWith(r) => steps(p, r, left - 1)
            | ~DrawingRefused() => println!("renderer=none")
        ) else if step(p, r, what, n) then
            steps(p, r, left - 1)
        else
            rend_close(r)
    end

fn run(p: Plat, r: Rend): void = let
    val @(w, h) = platform_dimensions(p)
    val () = println!("window=open w=", w, " h=", h)
    val () = fileref_flush(stdout_ref)
    val () = steps(p, r, 1000000)
in
    plat_close(p)
end

implement main() = let
    val () = (
        case+ test_window_open() of
        | ~TestWindowOpen(p, r) => run(p, r)
        | ~TestWindowNone() => println!("window=none")
    ): void
    val live = mem_live()
    val () = println!("live=", live)
in
    if live = 0 then 0 else 1
end
