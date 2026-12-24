(* The drawn frame, for the surface that shows it in a window (the src/surf_cpu_ directories, and nobody
   else). The surface borrows the pixels, reads them where they lie, and gives them back:

     val (rows, pixels | frame) = frame_lend(r)
     ... frame_changed(r, 0, age) and on from its last row, until a run is empty ...
     val () = frame_presented(r)
     val () = frame_return(pixels | r)

   The loan is linear: while it lasts r is no Rend, so nothing can draw, and a surface that keeps the
   pixels does not compile. What is done with a lent frame goes into a function of its own that takes
   r: !RendLent(l, c, h): the type checker does not follow the loan through the branches of an if.

   Every drawing that changes the pixels has an age, one more than the one before. What a buffer lacks
   is what changed after the age it holds, so a surface with one window asks after the age presented,
   and one with several buffers in turn remembers for each the age it was last filled at. *)
staload "foundation/pixel.sats"
staload "gfx/gfx.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_bands.sats"
staload "gfx_cpu/gfx_state.sats"

(* The renderer of a window, before its first frame. *)
fun render_over():<1> Rend

(* A renderer whose c pixels at l are lent; the frame has h rows. *)
vtypedef RendLent(l:addr,c:int,h:int) = RendBox(l, c, h, false)

(* The frame: w x h pixels from l on, rows from the top down with nothing between them. A pixel is four
   bytes: blue, green, red, 255. It has the size of the window but where that takes more memory than a
   program asks for: then it has the rows that fit. *)
typedef Frame(l:addr,w:int,h:int) = @{
    pixels = ptr(l),
    w = int(w),
    h = int(h)
}

(* Paints what is still to be painted and lends the pixels; row y begins at pixel y * w
   (frame_row). *)
fun frame_lend(r: !Rend >> RendLent(l, c, h)):<1> #[l:addr;
    c,w,h,n:int |
    0 < w;
    w <= PX_MAX;
    0 < h;
    h <= PX_MAX;
    0 < n;
    n <= c;
    c <= PIXELS_MAX
] (MUL(h, w, n), array_v(Pixel, l, c) | Frame(l, w, h))
fun frame_return{l:addr}{c,h:int}(
    pixels: array_v(Pixel, l, c) | r: !RendLent(l, c, h) >> Rend
):<!wrt> void

(* The first pixel of row y; y = h is the end of the frame. *)
fun frame_row{w,h,n:nat | w <= PX_MAX; n <= PIXELS_MAX}{y:nat | y <= h}(
    pf: MUL(h, w, n) | y: int(y),
    w: int(w)
):<> [b:nat | b <= n] (MUL(y, w, b) | int(b))

(* An age, by a name of this file: a surface imports nothing else of the renderer. *)
typedef AgeOfFrame = FrameAge

(* The age no drawing has: after it, every row changed. *)
fun frame_age_none():<> FrameAge
(* The age of the pixels lent. *)
fun frame_age{l:addr}{c,h:int}(r: !RendLent(l, c, h)):<> FrameAge
(* The age of the frame the window got last; none when it lost it. *)
fun frame_presented_age{l:addr}{c,h:int}(r: !RendLent(l, c, h)):<> FrameAge
(* The window has the pixels lent. *)
fun frame_presented{l:addr}{c,h:int}(r: !RendLent(l, c, h)):<!wrt> void
(* The window lost what it showed: the whole frame is due. *)
fun frame_lost(r: !Rend):<!wrt> void

(* The next rows from row y on that changed after an age, first .. last: neighbouring ones come as one
   run, runs come from the top down, and first = last when there is no more. *)
fun frame_changed{l:addr}{c,h:int}{y:nat | y <= h}(
    r: !RendLent(l, c, h),
    y: int(y),
    after: FrameAge
):<> RowRun(y, h)
