(* What is behind an open overlay, blurred: each pixel is the mean of nine by nine pixels of the frame
   as it was at the capture, radius apart both ways, laid over by its own alpha (what gfx_gl's
   BLUR_SOURCE computes). A pixel beyond the edge of the frame is the one at the edge. *)
staload "mem.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_place.sats"
staload "gfx_cpu/cpu_rows.sats"

(* So many rows of column sums are kept at most: a row radius below another one takes its sums from
   there. With a larger radius every row is summed from the ground. *)
#define ROWS_KEPT 9
(* A kept row holds two sums for each pixel of the copy and for each place the taps reach beside it: 72
   places at most while the radius is one whose rows are kept. A larger radius has one row alone, of at
   most eight times the width more. *)
#define KEPT_MARGIN 72
stadef KEPT_OF(w:int) = 2 * ROWS_KEPT * (w + KEPT_MARGIN)
stadef KEPT_MAX = 2 * ROWS_KEPT * (PX_MAX + KEPT_MARGIN)
(* So many pixels of a row are blurred at a time: their sums stay in the first cache. *)
#define STRIDE 512
(* The threes a stride needs: as many as its pixels and six radii more. *)
#define THREES_ACROSS 7
stadef THREES_MAX = THREES_ACROSS * PX_MAX

(* The blur whose rows are kept: k pixels from x on, done rows of it before the row next, whose sums
   go to the kept row slot. None are kept when done is 0. *)
typedef KeptRows = @{
    x = PxNat,
    k = PxNat,
    radius = PxPos,
    next = PxNat,
    done = PxNat,
    slot = natLt(ROWS_KEPT)
}

(* The part of a frame a blur reads, as it was at the capture: a box of w x h pixels, and room for the
   last so many rows of it that were taken; row y of the box is where every row that far from it was.
   And room for the sums of a blur. The storage is made when it is first needed and kept for the next
   blur. *)
datavtype Copy =
    {w,h,rows:pos | w <= PX_MAX; h <= PX_MAX; rows <= h}{n,c:nat |
        n <= c;
        c <= PIXELS_MAX
    }{m,q:nat |
        KEPT_OF(w) <= m;
        m <= KEPT_MAX;
        THREES_ACROSS * w <= q;
        q <= THREES_MAX
    }{l,l1,l2,l3:addr} COPY of (
        MUL(rows, w, n) | PxNat,
        PxNat,
        int(w),
        int(h),
        int(rows),
        int(c),
        arrayptr(Pixel, l, c),
        KeptRows,
        int(m),
        arrayptr(uint, l1, m),
        int(q),
        arrayptr(uint, l2, q),
        arrayptr(uint, l3, 2 * STRIDE)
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
(* So many rows above a row and as many below it, at most, are read by a blur that takes its sums from
   the row a radius above. *)
fun rows_beside(radius: PxPos):<> PxSumPos
(* The box of a w x h frame is what the blurs read from here on, and so many rows of it have room at
   once. A box without a pixel changes nothing. *)
fun copy_open{w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= PIXELS_MAX}(
    pf: MUL(h, w, n) | copy: &Copy >> _,
    w: int(w),
    h: int(h),
    box: PixelBox,
    rows: PxPos
):<1> void
(* The rows a .. b of the w x h frame, those of them the box has. *)
fun copy_take
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {a,b:nat | a <= b; b <= h}
(pf: MUL(h, w, n) | copy: !Copy, frame: &(@[Pixel][c]), w: int(w), a: int(a), b: int(b)):<!wrt> void
(* The rows a .. b of the w x h frame: their k pixels from x on. A blur painted a few rows at a time, from
   the top down, costs no more than one painted at once. *)
fun blur_rows
    {w,h,n,c:int | 0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX; 0 <= n; n <= c; c <= PIXELS_MAX}
    {x,k,a,b:nat | x + k <= w; a <= b; b <= h}
(
    pf: MUL(h, w, n) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    k: int(k),
    a: int(a),
    b: int(b),
    copy: !Copy,
    radius: PxPos,
    seal: uint
):<!wrt> void
