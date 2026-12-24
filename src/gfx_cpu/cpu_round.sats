(* A rectangle with round corners, a border and a soft edge: what the program of that shape computes on
   a graphics card (gfx_gl/shader_sources.sats, ROUND_SOURCE), row by row. The distance to the edge is
   worked out only where it matters: a row is one run of a single ink but for the pixels near its ends. *)
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_rows.sats"

typedef RoundShape = @{
    x = DrawPlace,
    y = DrawPlace,
    w = WindowY,
    h = WindowY,
    top_left = WindowH,
    top_right = WindowH,
    bottom_right = WindowH,
    bottom_left = WindowH,
    (* the colour runs from the upper edge of the soft rim to the lower one *)
    top = Pixel,
    bottom = Pixel,
    border = WindowH,
    border_color = Pixel,
    softness = WindowH
}

(* The rows a shape is drawn in share this: the shape measured from its centre, in pixels. *)
typedef RoundPlan = @{
    center_x = double,
    center_y = double,
    half_w = double,
    half_h = double,
    top_left = double,
    top_right = double,
    bottom_right = double,
    bottom_left = double,
    (* the distance from the edge where the shape begins to fade and the one where it is gone *)
    fade = double,
    gone = double,
    border = double,
    (* at this distance and deeper there is neither border nor fading *)
    plain = double,
    line = Shares,
    top = Shares,
    bottom = Shares,
    first_row = double,
    rows = double
}

(* How far beyond the rectangle a soft edge reaches. *)
fun round_rim(softness: WindowH):<> WindowH
fun round_plan(s: RoundShape):<> RoundPlan
(* The row y of the window, whose first pixel is at row in the frame: its pixels x0 .. x1. *)
fun round_row{row,w,c:int | RUN(row,w,c)}{x0,x1:nat | x0 <= x1; x1 <= w; w <= PX_MAX}(
    frame: &(@[Pixel][c]),
    row: int(row),
    w: int(w),
    y: PxNat,
    x0: int(x0),
    x1: int(x1),
    k: RoundPlan,
    seal: uint
):<!wrt> void
