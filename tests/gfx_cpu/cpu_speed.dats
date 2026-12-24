(* How long the processor's drawing takes for the screen of a document (draw_scenes.hats), no window.
   One way a frame can follow another is drawn over and over:

   setup      no frame at all: what the program costs before the first
   first      the first frame, the shapes of the letters still to be made (told by every other way)
   same       nothing changed
   row        a word of one line changed
   scrolled   the whole note moved: every row is another one
   blurred    a menu opens over a scrolled note, which is blurred behind it

   Beside the time it tells the instructions of a frame (~1 where the system gives no counter) and the
   most memory the program held after one: these do not depend on what else the machine does, and
   perf_budget.py keeps them in bounds.

   usage: cpu_speed <width> <height> <way> <frames> <generated tables> <source tables> *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "foundation/palette.sats"
staload "os/counters.sats"
staload "os/threads.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx_cpu/frame_out.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
#include "support/test_font_files.hats"
#include "gfx/draw_scenes.hats"

datatype Way =
    | WaySame
    | WayRow
    | WayScrolled
    | WayBlurred

(* What the frames took: writing them down, painting them, and the rows a window would be sent; the
   instructions of both, and the most bytes held after a frame. *)
typedef Taken = @{
    draw = llint,
    paint = llint,
    rows = llint,
    work = llint,
    held = Nat
}

macdef TAKEN_NONE = @{draw = 0LL, paint = 0LL, rows = 0LL, work = 0LL, held = 0}: Taken

(* The instructions so far. *)
fn worked(c: MaybeCounter): llint = if c >= 0 then counter_value(c) else 0LL

fn counting_from_here(): MaybeCounter = let
    val c = counter_open(CountInstructions())
    val () = if c >= 0 then counter_start(c) else ()
in
    c
end

fn now(): llint = monotonic_time()

fn frame_record(
    r: !Rend,
    t: !SceneTools,
    w: PxPos,
    h: PxPos,
    way: Way,
    n: natLte(1000000)
): void = let
    val still = @{from = 0, off = 0, edited = 3, word = "edited"}: NoteView
    val moved = @{from = n % 1000, off = n * 7 % 24, edited = 200000, word = ""}: NoteView
    val () = rend_begin(r, w, h)
    val () =
        case+ way of
        | WaySame() => scene_document(r, t, w, h, still)
        | WayRow() => scene_document(
                r,
                t,
                w,
                h,
                @{
                    from = 0,
                    off = 0,
                    edited = 3,
                    word = (if n % 2 = 0 then "edited" else "changed"): string
                }
            )
        | WayScrolled() => scene_document(r, t, w, h, moved)
        | WayBlurred() => let
                val () = scene_document(r, t, w, h, moved)
            in
                overlay(r, t, w, h)
            end
in
    rend_flush(r)
end

(* The rows from y on that changed since the frame before. *)
fun rows_sent{l:addr}{c:int}{h:nat | h <= PX_MAX}{y:nat | y <= h} .<h-y>. (
    r: !RendLent(l, c, h),
    h: int(h),
    y: int(y),
    sum: natLte(y)
): natLte(h) = let
    val run = frame_changed(r, y, frame_presented_age(r))
in
    if run.first < run.last then
        rows_sent(r, h, run.last, sum + (run.last - run.first))
    else
        sum
end

fn frame_paint(r: !Rend): Nat = let
    val (size, pixels | frame) = frame_lend(r)
    val rows = rows_sent(r, frame.h, 0, 0)
    val () = frame_presented(r)
    val () = frame_return(pixels | r)
in
    rows
end

fun frames{n,k:nat | n + k <= 1000000} .<n>. (
    r: !Rend,
    t: !SceneTools,
    w: PxPos,
    h: PxPos,
    way: Way,
    c: MaybeCounter,
    left: int(n),
    k: int(k),
    sum: Taken
): Taken =
    if left = 0 then
        sum
    else let
        val before = worked(c)
        val start = now()
        val () = frame_record(r, t, w, h, way, k)
        val drawn = now()
        val rows = frame_paint(r)
        val painted = now()
        val after = worked(c)
    in
        frames(
            r,
            t,
            w,
            h,
            way,
            c,
            left - 1,
            k + 1,
            @{
                draw = sum.draw + (drawn - start),
                paint = sum.paint + (painted - drawn),
                rows = sum.rows + g0int2int_int_llint(rows),
                work = sum.work + (after - before),
                held = max(sum.held, mem_live())
            }
        )
    end

(* Nanoseconds, rows and instructions of one frame. *)
fn told(name: string, c: MaybeCounter, n: intGte(1), sum: Taken): void = let
    val n = g0int2int_int_llint(n)
    val work = (if c >= 0 then sum.work / n else ~1LL): llint
in
    println!(
        "way=",
        name,
        " frames=",
        n,
        " draw_ns=",
        sum.draw / n,
        " paint_ns=",
        sum.paint / n,
        " rows=",
        sum.rows / n,
        " instructions=",
        work,
        " held_bytes=",
        sum.held
    )
end

fn way_of(name: string): Way =
    if name = "row" then
        WayRow()
    else if name = "scrolled" then
        WayScrolled()
    else if name = "blurred" then
        WayBlurred()
    else
        WaySame()

fn positive(text: string): [n:pos | n < 1000000] int(n) = let
    val v = int_word(g0string2int_int(text))
in
    if v < 1 then
        1
    else if v < 1000000 then
        v
    else
        999999
end

fn side(text: string): PxPos = let
    val v = positive(text)
in
    if v > 16384 then 16384 else v
end

implement main(argc, argv) =
    if argc = 7 then let
        val w = side(argv[1])
        val h = side(argv[2])
        val n = positive(argv[4])
        val r = render_over()
        val t = tools_open(r, argv[5], argv[6])
        val () =
            if argv[3] = "setup" then
                ()
            else let
                val way = way_of(argv[3])
                val c = counting_from_here()
                val () = told("first", c, 1, frames(r, t, w, h, way, c, 1, 0, TAKEN_NONE))
            in
                told(argv[3], c, n, frames(r, t, w, h, way, c, n, 1, TAKEN_NONE))
            end
        val () = tools_close(r, t)
        val () = rend_close(r)
    in
        0
    end else
        2
