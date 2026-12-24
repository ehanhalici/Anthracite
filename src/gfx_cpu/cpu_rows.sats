(* Runs of pixels side by side, one loop each: whole numbers, no test inside, so the compiler works on
   many pixels at once (a run holds the array itself, not the box it lies in: nothing is read again from
   one pixel to the next). A run lies inside its arrays by type. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/cpu_ink.sats"

(* Where row y of h rows of w begins in the n places they take: all of it lies in them. *)
fun{} row_start{w,h,n:nat | w <= PX_MAX; n <= SZ_MAX}{y:nat | y < h}(
    pf: MUL(h, w, n) | y: int(y),
    w: int(w)
):<> [b:nat | b + w <= n] int(b)

(* b .. b + n of the c pixels of a frame, and s .. s + n of the e texels they are painted with. *)
stadef RUN(b:int,n:int,c:int) = 0 <= b && 0 <= n && b + n <= c && c <= PIXELS_MAX
stadef TEXELS(s:int,n:int,e:int) = 0 <= s && s + n <= e && e <= SZ_MAX

(* One pixel all along: an opaque fill. *)
fun run_fill{b,n,c:int | RUN(b,n,c)}(
    frame: &(@[Pixel][c]),
    b: int(b),
    n: int(n),
    p: Pixel
):<!wrt> void
fun run_ink{b,n,c:int | RUN(b,n,c)}(
    frame: &(@[Pixel][c]),
    b: int(b),
    n: int(n),
    k: Ink,
    seal: uint
):<!wrt> void
(* The ink the cheapest way: a fill when it hides what is below, nothing when it is clear. *)
fun run_paint{b,n,c:int | RUN(b,n,c)}(
    frame: &(@[Pixel][c]),
    b: int(b),
    n: int(n),
    k: Ink,
    seal: uint
):<!wrt> void
(* An opaque colour through one byte of coverage a pixel. *)
fun run_cover{m:addr}{b,s,n,c,e:int | RUN(b,n,c); TEXELS(s,n,e)}(
    frame: &(@[Pixel][c]),
    b: int(b),
    texels: !arrayptr(byte, m, e),
    s: int(s),
    n: int(n),
    color: Pixel,
    seal: uint
):<!wrt> void
(* The same for a colour whose own alpha is below 255. *)
fun run_cover_thin{m:addr}{b,s,n,c,e:int | RUN(b,n,c); TEXELS(s,n,e)}(
    frame: &(@[Pixel][c]),
    b: int(b),
    texels: !arrayptr(byte, m, e),
    s: int(s),
    n: int(n),
    color: Pixel,
    seal: uint
):<!wrt> void
(* The pixels of a picture, each by its own alpha. *)
fun run_picture{m:addr}{b,s,n,c,e:int | RUN(b,n,c); TEXELS(s,n,e)}(
    frame: &(@[Pixel][c]),
    b: int(b),
    texels: !arrayptr(Pixel, m, e),
    s: int(s),
    n: int(n),
    seal: uint
):<!wrt> void
(* The pixels of the frame as they are, to another place. *)
fun run_copy{m:addr}{b,s,n,c,e:int | RUN(b,n,c); TEXELS(s,n,e)}(
    frame: &(@[Pixel][c]),
    b: int(b),
    target: !arrayptr(Pixel, m, e),
    s: int(s),
    n: int(n)
):<!wrt> void
(* The alpha of the finished frame (cpu_ink.sats PIXEL_SEAL). *)
fun run_seal{b,n,c:int | RUN(b,n,c)}(frame: &(@[Pixel][c]), b: int(b), n: int(n)):<!wrt> void
