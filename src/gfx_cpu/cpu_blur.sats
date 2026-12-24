(* What is behind an open overlay, blurred: each pixel is the mean of nine by nine pixels of the frame
   as it was at the capture, radius apart both ways, laid over by its own alpha (what gfx_gl's
   BLUR_SOURCE computes). A pixel beyond the edge of the frame is the one at the edge. *)
staload "mem.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_place.sats"
staload "gfx_cpu/cpu_rows.sats"

(* The part of a frame a blur reads, as it was at the capture, and room for the sums of one row: for each
   half of them w places and as many on both sides as nine taps reach. The storage is made when it is
   first needed and kept for the next blur. *)
#define ROW_SUMS 18
stadef SUMS_MAX = ROW_SUMS * PX_MAX

datavtype Copy =
    {w,h:pos | w <= PX_MAX; h <= PX_MAX}{n,c:nat | n <= c; c <= PIXELS_MAX}{m:nat |
        ROW_SUMS * w <= m;
        m <= SUMS_MAX
    }{l,l1,l2:addr} COPY of (
        MUL(h, w, n) | PxNat,
        PxNat,
        int(w),
        int(h),
        int(c),
        arrayptr(Pixel, l, c),
        int(m),
        arrayptr(uint, l1, m),
        arrayptr(uint, l2, m)
    )

fun copy_make():<1> Copy
fun copy_free(copy: Copy):<1> void

(* The pixels of the w x h frame a blur of the box reads. *)
fun blur_reach{x0,y0,x1,y1:int | BOX(x0,y0,x1,y1)}(
    box: PixelBoxAt(x0, y0, x1, y1),
    radius: PxPos,
    w: PxPos,
    h: PxPos
):<> PixelBox
(* Takes the box of the w x h pixels of the frame. *)
fun copy_take{c:nat | c <= PIXELS_MAX}{w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}(
    pf: MUL(h, w, n) | copy: &Copy >> _,
    frame: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    box: PixelBox
):<1> void
(* The row y of the window, whose first pixel is at row in the frame: its pixels x0 .. x1. *)
fun blur_row{row,w,c:int | RUN(row,w,c)}{x0,x1:nat | x0 <= x1; x1 <= w; w <= PX_MAX}(
    frame: &(@[Pixel][c]),
    row: int(row),
    w: int(w),
    y: PxNat,
    x0: int(x0),
    x1: int(x1),
    copy: !Copy,
    radius: PxPos,
    seal: uint
):<!wrt> void
