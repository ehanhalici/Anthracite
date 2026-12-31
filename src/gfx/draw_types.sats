(* The words of drawing: what a quad is painted with, where something is drawn, and the clips. Pure
   types without a renderer: the state of every drawing backend (gfx/gfx.sats) is built of them. *)
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"

(* What a quad is painted with: nothing yet, its own colour, its colour through the coverage of an
   R8 texture, or the pixels of an RGBA texture. *)
datatype Shade =
      ShadeNone
    | ShadeSolid
    | ShadeAlpha
    | ShadeRgba

(* A number for each shade, as a drawing program is told it: ~1 for none, then 0, 1 and 2. *)
fun shade_code(m: Shade):<> [r:int | ~1 <= r; r <= 2] int(r)

(* Where something is drawn: a place in the window and a few extents on (a picture centred in its
   pane, a text inside a widget far right of the window). An int holds the height of the
   window less such a place and an extent (PxNat): the scissor's origin. *)
stadef DRAW_PLACE_MAX = 126 * PX_MAX

typedef DrawPlace = [v:int | ~DRAW_PLACE_MAX <= v; v <= DRAW_PLACE_MAX] int(v)

(* Where a slanted stroke starts: a window's side further on it is still such a place. Its way is to the right, and down or
   up as far. *)
typedef SlantPlace = [v:int | ~(DRAW_PLACE_MAX - PX_MAX) <= v; v <= DRAW_PLACE_MAX - PX_MAX] int(v)

datatype Slant =
    | SlantDown
    | SlantUp

(* Where a rectangle starts from the top: such a place, or the bottom edge of a box of a document,
   which starts at a window distance (WindowY) and is at most as tall as a view (WindowH). *)
typedef RectTop = [v:int | ~DRAW_PLACE_MAX <= v; v < WINDOW_Y_MAX + WINDOW_Y_MAX] int(v)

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

(* What child leaves of parent. *)
fun render_clip_intersection(parent: RenderClipBox, child: RenderClip):<> RenderClipBox
(* The clip that cuts nothing: the whole window. *)
fun viewport_box(width: PxPos, height: PxPos):<> RenderClipBox
fun clip_is(a: RenderClipBox, b: RenderClipBox):<> bool

(* The channels of a colour (0xRRGGBBAA), each from 0 to 1. *)
fun color_red(c: uint):<> float
fun color_green(c: uint):<> float
fun color_blue(c: uint):<> float
fun color_alpha(c: uint):<> float
