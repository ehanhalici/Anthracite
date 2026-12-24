(* The rows of a frame that changed, on their way into the picture the window is shown from. Pure but for the picture: no
   call of Windows. *)
staload "foundation/pixel.sats"
staload "gfx_cpu/frame_out.sats"

(* The most pixels a frame has: the bytes of a size (SZ_MAX). *)
stadef FRAME_PIXELS_MAX = 268435455

(* Which rows were written: count of them, all within first .. last; first = last when none was. *)
typedef RowsWritten(h:int) = [a,b,k:nat | a <= b; b <= h; k <= b - a] @{
    first = int(a),
    last = int(b),
    count = int(k)
}

(* The rows of the frame that is lent that changed after the age go to the same place of the picture, which has as many
   pixels. *)
fun changed_rows_written
    {l:addr}
    {c,w,h,n:nat | w <= PX_MAX; h <= PX_MAX; n <= c; c <= FRAME_PIXELS_MAX}
(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    frame: Frame(l, w, h),
    picture: &(@[uint][n]) >> _,
    after: AgeOfFrame
):<!wrt> RowsWritten(h)
