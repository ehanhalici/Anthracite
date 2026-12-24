#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/frame_out.sats"
staload "surf_cpu_win32/frame_rows.sats"

fun words_written{c,d:int}{b,e:nat | b <= e; e <= c; e <= d; e <= FRAME_PIXELS_MAX} .<e-b>. (
    from: &(@[uint][c]),
    into: &(@[uint][d]) >> _,
    b: int(b),
    e: int(e)
):<!wrt> void =
    if b < e then let
        val () = array_set_at_gint<uint>(into, b, array_get_at_gint<uint>(from, b))
    in
        words_written(from, into, b + 1, e)
    end else
        ()

(* The rows y0 .. y1. *)
fn run_written
    {c,d:int}
    {w,h,n:nat | w <= PX_MAX; n <= c; n <= d; n <= FRAME_PIXELS_MAX}
    {y0,y1:nat | y0 <= y1; y1 <= h}
(
    size: MUL(h, w, n) | from: &(@[uint][c]),
    into: &(@[uint][d]) >> _,
    w: int(w),
    y0: int(y0),
    y1: int(y1)
):<!wrt> void = let
    val (before | b) = frame_row(size | y0, w)
    val (all | e) = frame_row(size | y1, w)
    prval run = mul_make{y1 - y0,w}()
    prval () = mul_nat_nat_nat(run)
    prval () = mul_isfun(mul_distribute2(before, run), all)
in
    words_written(from, into, b, e)
end

(* From row y on; k rows are written before it, from row a on, and the last of them ends at b. *)
fun runs_written
    {l:addr}
    {c,w,h,n:nat | w <= PX_MAX; h <= PX_MAX; n <= c; c <= FRAME_PIXELS_MAX}
    {a,b,k,y:nat | a <= b; b <= y; y <= h; k <= b - a}
    .<h-y>.
(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    frame: Frame(l, w, h),
    into: &(@[uint][n]) >> _,
    after: AgeOfFrame,
    y: int(y),
    written: @{first = int(a), last = int(b), count = int(k)}
):<!wrt> RowsWritten(h) = let
    val run = frame_changed(r, y, after)
    val y0 = run.first
    val y1 = run.last
in
    if y0 < y1 then let
        val () = run_written(size | !(frame.pixels), into, frame.w, y0, y1)
    in
        if written.count > 0 then
            runs_written(
                size, pixels | r,
                frame,
                into,
                after,
                y1,
                @{first = written.first, last = y1, count = written.count + (y1 - y0)}
            )
        else
            runs_written(
                size, pixels | r,
                frame,
                into,
                after,
                y1,
                @{first = y0, last = y1, count = y1 - y0}
            )
    end else
        written
end

implement changed_rows_written(size, pixels | r, frame, picture, after) =
    runs_written(size, pixels | r, frame, picture, after, 0, @{first = 0, last = 0, count = 0})
