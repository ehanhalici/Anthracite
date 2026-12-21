staload "mem.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"

absviewtype Rend = ptr

datatype Shade =
      ShadeNone
    | ShadeSolid
    | ShadeAlpha
    | ShadeRgba

(* Where something is drawn: a place in the window and a few extents on (a picture centred in its
   pane, a text inside a widget far right of the window). It leaves room in an int for the height of
   the window and an extent (PxNat) beside it. *)
stadef DRAW_PLACE_MAX = 120 * PX_MAX

typedef DrawPlace = [v:int | ~DRAW_PLACE_MAX <= v; v <= DRAW_PLACE_MAX] int(v)

fun rend_open(): Rend
fun rend_close(r: Rend): void
fun rend_begin(r: !Rend, w: PxPos, h: PxPos): void
fun rend_flush(r: !Rend): void
fun rend_rect(r: !Rend, x: int, y: int, w: int, h: int, c: uint): void
fun rend_rect_grad(r: !Rend, x: int, y: int, w: int, h: int, c_top: uint, c_bot: uint): void
fun rend_rrect(r: !Rend, x: int, y: int, w: int, h: int, rad: WindowH, c: uint): void
fun rend_rrect_ex(
    r: !Rend,
    x: int,
    y: int,
    w: int,
    h: int,
    rtl: WindowH,
    rtr: WindowH,
    rbr: WindowH,
    rbl: WindowH,
    c_top: uint,
    c_bot: uint,
    bth: WindowH,
    bcol: uint,
    softness: WindowH
): void
fun rend_quad(
    r: !Rend,
    tex: uint,
    mode: Shade,
    x: DrawPlace,
    y: DrawPlace,
    w: WindowY,
    h: WindowY,
    u0: double,
    v0: double,
    u1: double,
    v1: double,
    c: uint
): void
fun rend_quad_pixels(
    r: !Rend,
    tex: uint,
    mode: Shade,
    x: double,
    y: double,
    w: double,
    h: double,
    u0: double,
    v0: double,
    u1: double,
    v1: double,
    c: uint
): void

(* A clip a caller asks for: a place in the window and an extent (a negative one draws nothing). *)
typedef RenderClip = @{
    x = DrawPlace,
    y = DrawPlace,
    width = WindowY,
    height = WindowY
}

(* A clip in force: a rectangle inside the viewport, which starts at 0, 0 (a rectangle beside it is
   empty). *)
typedef RenderClipBox = @{
    x = [v:nat | v <= DRAW_PLACE_MAX] int(v),
    y = [v:nat | v <= DRAW_PLACE_MAX] int(v),
    width = PxNat,
    height = PxNat
}

(* Nested clips only restrict the current parent; pop restores it exactly. *)
fun render_clip_intersection(parent: RenderClipBox, child: RenderClip):<> RenderClipBox
fun rend_clip_push(r: !Rend, x: DrawPlace, y: DrawPlace, width: WindowY, height: WindowY): void
fun rend_clip_pop(r: !Rend): void
fun rend_capture(r: !Rend): void
fun rend_blur_rect(r: !Rend, x: int, y: int, w: int, h: int, radius: PxPos): void
fun rend_tex_r8(r: !Rend, tex: uint, w: PxPos, h: PxPos): uint
(* Writes a rectangle of an R8 texture without flushing the batch: the caller writes only texels
   no queued quad samples, or flushes first. *)
fun rend_tex_sub_r8(r: !Rend, tex: uint, x: PxNat, y: PxNat, w: PxPos, h: PxPos, pixels: ptr): void
(* Uploads the w x h rectangle at byte off of an indexed pixel owner; off < n is proven. *)
fun rend_tex_sub_bufn{n:nat}{o:nat | o < n}(
    r: !Rend,
    tex: uint,
    x: PxNat,
    y: PxNat,
    w: PxPos,
    h: PxPos,
    pixels: !BufN(n),
    off: int(o)
): void
fun rend_tex_rgba(r: !Rend, w: PxPos, h: PxPos, pixels: ptr): uint
fun rend_tex_free(tex: uint): void
