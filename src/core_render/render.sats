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
   pane, a text inside a widget far right of the window). An int holds the height of the
   window less such a place and an extent (PxNat): the scissor's origin. *)
stadef DRAW_PLACE_MAX = 126 * PX_MAX

typedef DrawPlace = [v:int | ~DRAW_PLACE_MAX <= v; v <= DRAW_PLACE_MAX] int(v)

(* Where a rectangle starts from the top: such a place, or the bottom edge of a box of a document,
   which starts at a window distance (WindowY) and is at most as tall as a view (WindowH). *)
typedef RectTop = [v:int | ~DRAW_PLACE_MAX <= v; v < WINDOW_Y_MAX + WINDOW_Y_MAX] int(v)

fun rend_open(): Rend
fun rend_close(r: Rend): void
fun rend_begin(r: !Rend, w: PxPos, h: PxPos): void
fun rend_flush(r: !Rend): void
fun rend_rect(r: !Rend, x: DrawPlace, y: RectTop, w: WindowY, h: WindowY, c: uint): void
fun rend_rect_grad(
    r: !Rend,
    x: DrawPlace,
    y: RectTop,
    w: WindowY,
    h: WindowY,
    c_top: uint,
    c_bot: uint
): void
fun rend_rrect(
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    w: WindowY,
    h: WindowY,
    rad: WindowH,
    c: uint
): void
fun rend_rrect_ex(
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    w: WindowY,
    h: WindowY,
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
typedef RenderClipBoxAt(x:int,y:int,w:int,h:int) = @{
    x = int(x),
    y = int(y),
    width = int(w),
    height = int(h)
}

typedef RenderClipBox =
    [x,y,w,h:nat |
        x <= DRAW_PLACE_MAX;
        y <= DRAW_PLACE_MAX;
        w <= PX_MAX;
        h <= PX_MAX
    ] RenderClipBoxAt(x, y, w, h)

(* A clip pushed and not popped yet, over the parent clip (x, y, w, h). It is linear: a push without
   its pop does not compile, and the pop takes the parent the push gave, not another one. *)
dataview ClipOpen(x:int,y:int,w:int,h:int) =
    ClipOpened(x, y, w, h)

vtypedef ClipPushed =
    [x,y,w,h:nat | x <= DRAW_PLACE_MAX; y <= DRAW_PLACE_MAX; w <= PX_MAX; h <= PX_MAX] (
        ClipOpen(x, y, w, h) | RenderClipBoxAt(x, y, w, h)
    )

(* Nested clips only restrict the current parent, which the push gives back to its caller: the
   renderer holds the clip in force alone, and pop puts the parent back exactly. Neither draws the
   batch: a quad inside the clip joins it, one outside is dropped, and only one the clip's edge
   cuts draws the batch and moves the scissor. *)
fun render_clip_intersection(parent: RenderClipBox, child: RenderClip):<> RenderClipBox
fun rend_clip_push(
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    width: WindowY,
    height: WindowY
): ClipPushed
fun rend_clip_pop{x,y,w,h:nat | x <= DRAW_PLACE_MAX; y <= DRAW_PLACE_MAX; w <= PX_MAX; h <= PX_MAX}(
    pf: ClipOpen(x, y, w, h) | r: !Rend,
    parent: RenderClipBoxAt(x, y, w, h)
): void
fun rend_capture(r: !Rend): void
fun rend_blur_rect(
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    w: WindowY,
    h: WindowY,
    radius: PxPos
): void
fun rend_tex_r8(r: !Rend, tex: uint, w: PxPos, h: PxPos): uint
(* Writes a rectangle of an R8 texture without flushing the batch: the caller writes only texels
   no queued quad samples, or flushes first. *)
fun rend_tex_sub_r8(r: !Rend, tex: uint, x: PxNat, y: PxNat, w: PxPos, h: PxPos, pixels: ptr): void
(* Uploads the w x h rectangle at byte off of an indexed pixel owner whose rows are row bytes apart;
   off < n is proven. The row length is set for this upload alone. *)
fun rend_tex_sub_bufn{n:nat}{o:nat | o < n}(
    r: !Rend,
    tex: uint,
    x: PxNat,
    y: PxNat,
    w: PxPos,
    h: PxPos,
    pixels: !BufN(n),
    row: PxPos,
    off: int(o)
): void
fun rend_tex_rgba(r: !Rend, w: PxPos, h: PxPos, pixels: ptr): uint
fun rend_tex_free(tex: uint): void
