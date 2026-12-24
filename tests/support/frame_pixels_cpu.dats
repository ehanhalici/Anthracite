(* The processor: the pixels are the program's own (gfx_cpu/frame_out.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx/gfx.sats"
staload "gfx_cpu/frame_out.sats"
staload "support/frame_pixels.sats"
#include "support/frame_pixels_sample.hats"

(* The bytes blue, green, red, alpha of a pixel as red, green, blue, alpha. *)
fn told_of(pixel: uint): Int = let
    val red = (pixel >> 16) land 0xFFu
    val blue = (pixel land 0xFFu) << 16
in
    airlock_int(g0uint2int_uint_int((pixel land 0xFF00FF00u) lor red lor blue))
end

(* The pixels from i on of the w that begin at b, into the words of out from k on. *)
fun row_read{l:addr}{c,n:nat}{b,i,w,k:nat | i <= w; b + w <= c} .<w-i>. (
    pixels: !array_v(uint, l, c) | p: ptr(l),
    b: int(b),
    i: int(i),
    w: int(w),
    out: !BufN(n),
    k: int(k)
): void =
    if i < w then let
        val told = told_of(array_get_at_gint<uint>(!p, b + i))
        val () =
            if 4 * k + 4 <= bufn_capacity(out) then
                bufn_set32(out, k, told)
            else
                ()
    in
        row_read(pixels | p, b, i + 1, w, out, k + 1)
    end else
        ()

(* The rows from the one numbered y on, up the frame, left of them: x .. x + w of each. *)
fun rows_read
    {l:addr}
    {c,a,h,m,n:nat | 0 < a; a <= PX_MAX; h <= PX_MAX; m <= c; m <= 268435455}
    {x,w,y,left,k:nat | x + w <= a; y < h; left <= y + 1}
    .<left>.
(
    size: MUL(h, a, m), pixels: !array_v(uint, l, c) | frame: Frame(l, a, h),
    x: int(x),
    w: int(w),
    y: int(y),
    left: int(left),
    out: !BufN(n),
    k: int(k)
): void =
    if left > 0 then let
        val (row | b) = frame_row(size | y, frame.w)
        val (next | e) = frame_row(size | y + 1, frame.w)
        prval () = mul_isfun(mul_add_const{1}(row), next)
        val () = row_read(pixels | frame.pixels, b + x, 0, w, out, k)
    in
        if y > 0 then
            rows_read(size, pixels | frame, x, w, y - 1, left - 1, out, k + w)
        else
            ()
    end else
        ()

fn frame_read{l:addr}{c,a,h,m,n:nat | 0 < a; a <= PX_MAX; h <= PX_MAX; m <= c; m <= 268435455}(
    size: MUL(h, a, m), pixels: !array_v(uint, l, c) | frame: Frame(l, a, h),
    x: Int,
    y: Int,
    w: Int,
    h: Int,
    out: !BufN(n)
): void = let
    val rows = frame.h
in
    if x < 0 then
        frame_box_failed()
    else if y < 0 then
        frame_box_failed()
    else if w < 1 then
        frame_box_failed()
    else if h < 1 then
        frame_box_failed()
    else if x + w > frame.w then
        frame_box_failed()
    else if y + h > rows then
        frame_box_failed()
    else if h > bufn_capacity(out) / 4 / w then
        frame_box_failed()
    else
        rows_read(size, pixels | frame, x, w, rows - 1 - y, h, out, 0)
end

implement frame_pixels_read(r, x, y, w, h, b) = let
    val (size, pixels | frame) = frame_lend(r)
    val () = frame_read(
        size, pixels | frame,
        airlock_int(x),
        airlock_int(y),
        airlock_int(w),
        airlock_int(h),
        b
    )
in
    frame_return(pixels | r)
end

(* The frame is painted when it is lent. *)
implement frame_finish(r) = let
    val (_, pixels | _) = frame_lend(r)
in
    frame_return(pixels | r)
end
