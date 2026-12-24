(* The pieces of a frame, painted: the one place where they become pixels. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_blur.sats"
staload "gfx_cpu/cpu_list.sats"
staload "gfx_cpu/cpu_textures.sats"

(* The pieces i .. j on the rows y0 .. y1 of the w x h frame; a capture among them paints nothing. *)
fun pieces_paint
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {k,m:nat}
    {i,j:nat | i <= j; j <= k; j <= SZ_MAX}
    {y0,y1:nat | y0 <= y1; y1 <= h}
(
    pf: MUL(h, w, n) | frame: &(@[Pixel][c]),
    w: int(w),
    y0: int(y0),
    y1: int(y1),
    pieces: !Pieces(k),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: !Copy,
    i: int(i),
    j: int(j),
    seal: uint
):<!wrt> void
