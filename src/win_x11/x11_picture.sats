(* What a surface that sends pixels asks of the X server: the visual a window has by default, and a picture
   that the server keeps, which the rows of a frame go into and the window is filled from. A large image
   goes to the server in many requests; the window gets the rows of a frame in one. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"

(* How the server reads a pixel. *)
datatype PixelReading =
    (* each colour has bits of its own in it *)
    | PixelTrueColor
    (* as a place in a table of colours, or as a shade *)
    | PixelOther

(* The visual that a window of a screen has when it is asked for no other. *)
typedef DefaultVisual = @{
    visual = ptr,
    reading = PixelReading,
    (* the bits of a pixel, and which of them each colour has *)
    depth = [d:int] int(d),
    red = ulint,
    green = ulint,
    blue = ulint
}

fun x11_default_visual{s:int}(dpy: ptr, screen: int(s)):<!ref> DefaultVisual

(* A picture of h rows of w pixels in the server, of the default visual, by its name there. It is the
   server's memory: it is freed once, before the connection ends. *)
datavtype Picture(w:int,h:int) =
    {0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX} PICTURE(w, h) of (ulint, int(w), int(h))

(* A picture for the window win; what it shows is not known until all of its rows are put. *)
fun x11_picture_make{w,h:pos | w <= PX_MAX; h <= PX_MAX}(
    dpy: ptr,
    win: ulint,
    w: int(w),
    h: int(h)
):<1> Picture(w, h)
fun x11_picture_free{w,h:int}(dpy: ptr, picture: Picture(w, h)):<1> void

(* The rows y0 .. y1 of a frame, put where they are in it into the picture. The frame is h rows of w pixels
   from first on, with nothing between them; a pixel is the bytes blue, green, red and one that is not
   shown. The pixels are read where they lie, before this returns. *)
fun x11_rows_put{l:addr}{c,w,h,n:int | n <= c; 4 * n <= I32_MAX}{y0,y1:nat | y0 < y1; y1 <= h}(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | dpy: ptr,
    into: !Picture(w, h),
    first: ptr(l),
    y0: int(y0),
    y1: int(y1)
):<1> void
(* The rows y0 .. y1 of the picture, shown where they are in it in the window, all at once. *)
fun x11_rows_show{w,h:int}{y0,y1:nat | y0 < y1; y1 <= h}(
    dpy: ptr,
    win: ulint,
    from: !Picture(w, h),
    y0: int(y0),
    y1: int(y1)
):<1> void
(* The server does not answer x11_rows_show: it would tell of every one that nothing was missing. *)
fun x11_shows_unanswered(dpy: ptr):<1> void
(* What was asked of the server goes out now. *)
fun x11_flush(dpy: ptr):<!wrt> void
