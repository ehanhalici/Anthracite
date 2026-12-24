(* A row of pixels painted with texels that do not fall one on a pixel: each pixel takes the four texels
   around its centre by their distances, as OpenGL's linear filter does. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_place.sats"
staload "gfx_cpu/cpu_rows.sats"

(* The run b .. b + n of the frame, across the texture of w x h along a walk; down is the place of the
   row in the texture. A coverage paints with the colour through it; a picture is multiplied by it. *)
fun run_cover_between
    {m:addr}
    {b,n,c:int | RUN(b,n,c)}
    {w,h,e:pos | w <= PX_MAX; h <= PX_MAX; e <= SZ_MAX}
(
    pf: MUL(h, w, e) | frame: &(@[Pixel][c]),
    b: int(b),
    n: int(n),
    texels: !arrayptr(byte, m, e),
    w: int(w),
    h: int(h),
    across: Walk,
    down: double,
    color: Pixel,
    seal: uint
):<!wrt> void
fun run_picture_between
    {m:addr}
    {b,n,c:int | RUN(b,n,c)}
    {w,h,e:pos | w <= PX_MAX; h <= PX_MAX; e <= SZ_MAX}
(
    pf: MUL(h, w, e) | frame: &(@[Pixel][c]),
    b: int(b),
    n: int(n),
    texels: !arrayptr(Pixel, m, e),
    w: int(w),
    h: int(h),
    across: Walk,
    down: double,
    color: Pixel,
    seal: uint
):<!wrt> void
