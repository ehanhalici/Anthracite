(* Which rows of a frame go into the picture a window of Windows is shown from (surf_cpu_win32/frame_rows.sats): those
   that changed, as they are, and no other. No window; it runs on every system. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "mem.sats"
staload "airlock.sats"
#include "mem_array.hats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_bands.sats"
staload "gfx_cpu/frame_out.sats"
staload "surf_cpu_win32/frame_rows.sats"
#include "gfx_cpu/frame_checks.hats"

(* Four bands of 16 rows, 200 pixels each; the last one is 4 rows high. *)
#define WIDE 200
#define HIGH 52
#define PIXELS 10400

(* What the picture holds before a frame goes there: a color no frame has, for the fourth byte of a pixel is 255. *)
macdef UNTOUCHED = 0x12345678u

typedef Seen = @{
    first = int,
    last = int,
    count = int,
    written = int,
    wrong = int
}

(* The pixels that were written, and how many of them are not those of the frame. *)
fun pixels_seen{c:nat | PIXELS <= c; c <= PIXELS_MAX}{i:nat | i <= PIXELS} .<PIXELS-i>. (
    frame: &(@[uint][c]),
    picture: &(@[uint][PIXELS]),
    i: int(i),
    written: natLte(i),
    wrong: natLte(i)
): @(int, int) =
    if i < PIXELS then let
        val had = array_get_at_gint<uint>(picture, i)
    in
        if had = UNTOUCHED then
            pixels_seen(frame, picture, i + 1, written, wrong)
        else if had = array_get_at_gint<uint>(frame, i) then
            pixels_seen(frame, picture, i + 1, written + 1, wrong)
        else
            pixels_seen(frame, picture, i + 1, written + 1, wrong + 1)
    end else
        @(written, wrong)

fn nothing_seen(): Seen = @{first = ~1, last = ~1, count = ~1, written = ~1, wrong = ~1}

fn frame_seen
    {l:addr}
    {c,w,h,n:int | 0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX; 0 < n; n <= c; c <= PIXELS_MAX}
(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    frame: Frame(l, w, h),
    after: AgeOfFrame
): Seen =
    if frame.w <> WIDE then
        nothing_seen()
    else if frame.h <> HIGH then
        nothing_seen()
    else let
        prval () = mul_isfun(mul_make{HIGH,WIDE}(), size)
        var picture = @[uint][PIXELS] (UNTOUCHED)
        val rows = changed_rows_written(size, pixels | r, frame, picture, after)
        val p = frame.pixels
        val @(written, wrong) = pixels_seen(!p, picture, 0, 0, 0)
        val () = frame_presented(r)
    in
        @{
            first = rows.first,
            last = rows.last,
            count = rows.count,
            written = written,
            wrong = wrong
        }
    end

(* What goes into the picture of the frame drawn last: of all its rows, or of those after the frame the window got last. *)
fn rows_since_last(r: !Rend): Seen = let
    val (size, pixels | frame) = frame_lend(r)
    val seen = frame_seen(size, pixels | r, frame, frame_presented_age(r))
    val () = frame_return(pixels | r)
in
    seen
end

fn rows_of_all(r: !Rend): Seen = let
    val (size, pixels | frame) = frame_lend(r)
    val seen = frame_seen(size, pixels | r, frame, frame_age_none())
    val () = frame_return(pixels | r)
in
    seen
end

(* A ground and three marks, one in each of the bands 0, 2 and 3. *)
fn drawn(r: !Rend, top: uint, middle: uint, bottom: uint): void = let
    val () = rend_begin(r, WIDE, HIGH)
    val () = rend_rect(r, 0, 0, 60, HIGH, 0x202020FFu)
    val () = rend_rect(r, 10, 4, 8, 8, top)
    val () = rend_rect(r, 30, 35, 8, 8, middle)
    val () = rend_rect(r, 50, 49, 8, 2, bottom)
in
    rend_flush(r)
end

fn seen_as(
    what: string,
    seen: Seen,
    first: int,
    last: int,
    count: natLte(HIGH)
): [x:nat | x <= 1] int(x) = let
    val right =
        seen.first = first
            andalso seen.last = last
            andalso seen.count = count
            andalso seen.written = count * WIDE
            andalso seen.wrong = 0
    val () =
        if right then
            ()
        else
            println!(
                "first=",
                seen.first,
                " last=",
                seen.last,
                " count=",
                seen.count,
                " written=",
                seen.written,
                " wrong=",
                seen.wrong
            )
in
    check(what, right)
end

macdef RED = 0xFF0000FFu
macdef GREEN = 0x00FF00FFu
macdef BLUE = 0x0000FFFFu

fn cases(r: !Rend): Missed = let
    val () = drawn(r, RED, RED, RED)
    val all = seen_as("the first frame", rows_since_last(r), 0, 52, 52)
    val () = drawn(r, RED, RED, RED)
    val same = seen_as("the same frame", rows_since_last(r), 0, 0, 0)
    val () = drawn(r, RED, GREEN, RED)
    val middle = seen_as("the middle", rows_since_last(r), 32, 48, 16)
    val () = drawn(r, RED, GREEN, BLUE)
    val bottom = seen_as("the last rows", rows_since_last(r), 48, 52, 4)
    val () = drawn(r, GREEN, GREEN, RED)
    val both = seen_as("the top and the bottom", rows_since_last(r), 0, 52, 20)
    val again = seen_as("a new picture", rows_of_all(r), 0, 52, 52)
    val none = seen_as("and nothing after it", rows_since_last(r), 0, 0, 0)
    val () = frame_lost(r)
    val lost = seen_as("a window that lost it", rows_since_last(r), 0, 52, 52)
in
    all + same + middle + bottom + both + again + none + lost
end

implement main() = let
    val before = mem_live()
    val r = render_over()
    val wrong = cases(r)
    val () = rend_close(r)
    val live = mem_live() - before
    val () = println!("event=frame_rows_contracts wrong=", wrong, " live=", live)
in
    if wrong > 0 then 1 else if live = 0 then 0 else 1
end
