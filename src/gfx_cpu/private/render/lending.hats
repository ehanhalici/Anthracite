(* The frame for the surface: gfx_cpu/frame_out.sats. *)

fn pixel_count{w,h,n:nat | n <= PIXELS_MAX}(pf: MUL(h, w, n) | w: int(w), h: int(h)):<> int(n) = let
    prval () = mul_elim(pf)
in
    arith_mul(h, w)
end

(* Whether the bands that changed are enough, or the whole frame is painted (painting.hats). *)
datatype WayToPaint =
    | PaintChanged
    | PaintInOrder

(* The one capture of a frame none of whose pieces is painted yet; ~1 for any other frame. *)
fn only_capture{k,i:nat | i <= k; k <= SZ_MAX}(
    pieces: !Pieces(k),
    k: int(k),
    i: int(i)
):<> [j:int | ~1 <= j; j < k] int(j) = let
    val j = next_capture(pieces, k, i)
in
    if i > 0 then
        ~1
    else if j < k then
        if next_capture(pieces, k, j + 1) < k then
            ~1
        else
            j
    else
        ~1
end

(* The pieces from i on, over all rows, and the alpha of the finished frame. *)
fn paint_whole
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {k,m,i:nat | i <= k; k <= SZ_MAX}
(
    pf: MUL(h, w, n) | frame: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    pieces: !Pieces(k),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: &Copy >> _,
    i: int(i),
    k: int(k)
):<1> void = let
    val nothing = @{x0 = 0, y0 = 0, x1 = 0, y1 = 0}: PixelBox
    val () = paint_in_order(pf | frame, w, h, pieces, shapes, shelf, copy, i, k, nothing)
in
    run_seal(frame, 0, pixel_count(pf | w, h))
end

fn way_to_paint(capture: Capture, painted: Nat):<> WayToPaint =
    if painted > 0 then
        PaintInOrder()
    else
        case+ capture of
        | CaptureNone() => PaintChanged()
        | CaptureTaken() => PaintInOrder()

(* The pieces from i on, or all of them on the bands that changed after an age. *)
fn paint_due
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {k,m,i:nat | i <= k; k <= SZ_MAX}
(
    pf: MUL(h, w, n) | frame: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    bands: !Bands(h),
    pieces: !Pieces(k),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: &Copy >> _,
    i: int(i),
    k: int(k),
    after: FrameAge,
    way: WayToPaint
):<1> void =
    case+ way of
    | PaintChanged() =>
        paint_changed(pf | frame, w, h, bands, pieces, shapes, shelf, copy, 0, after)
    | PaintInOrder() => let
            val j = only_capture(pieces, k, i)
        in
            if j < 0 then
                paint_whole(pf | frame, w, h, pieces, shapes, shelf, copy, i, k)
            else
                paint_around(pf | frame, w, h, pieces, shapes, shelf, copy, j, k)
        end

(* A frame painted in one go may be painted again from the ground, when more is drawn before the next
   rend_begin; one painted in parts goes on from where it is. *)
fn painted_after{i,k:nat}(i: int(i), k: int(k)):<> [j:nat | j <= k] int(j) = if i > 0 then k else 0

(* What is not painted yet is painted, and the alpha of every pixel is 255 after it. *)
fn paint_rest(r: !Rend):<1> void = let
    val+ @REND(canvas, bands, pieces, painted, shapes, shelf, copy, s) = r
    val () = s.waiting := WaitingFree()
    val changed = bands_take(bands, s.age + 1ull)
in
    if changed then let
        val t0 = performance_mark()
        val () = performance_note(PERF_GL_FLUSH_CALLS, 1)
        val before = s.age
        val () = s.age := before + 1ull
        val+ @CANVAS(pf, here, _ | p, _, w, h) = canvas
        prval PixelsHere(pixels) = here
        val k = listed_count(pieces)
        val () = paint_due(
            pf | !p,
            w,
            h,
            bands,
            pieces,
            shapes,
            shelf,
            copy,
            painted,
            k,
            before,
            way_to_paint(s.capture, painted)
        )
        val () = painted := painted_after(painted, k)
        prval () = here := PixelsHere(pixels)
        prval () = fold@(canvas)
        prval () = fold@(r)
    in
        performance_mark_end(PERF_PHASE_REND_FLUSH, t0)
    end else
        fold@(r)
end

(* When the caller may change texels the waiting pieces read, they are painted first (paint_if_due);
   else the pieces wait for the surface, and a frame that is never shown costs no pixel. *)
implement rend_flush(r) = let
    val+ @REND(_, _, pieces, painted, _, _, _, s) = r
    val () =
        if painted < listed_count(pieces) then
            s.waiting := WaitingFirst()
        else
            ()
in
    fold@(r)
end

extern prfun pixels_lent{p:addr}{c,h:int}(
    here: PixelsAt(p, c, h, null, 0, 0, true)
): (PixelsAt(p, c, h, p, c, h, false), array_v(Pixel, p, c))

primplement pixels_lent{p}{c,h}(here) = let
    prval PixelsHere(pixels) = here
in
    (PixelsLent(), pixels)
end

(* The type of a renderer whose pixels are lent names the rows of its frame. *)
prfn rows_lent{p,l:addr}{c,h,d,g:int}(lent: !PixelsAt(p, c, h, l, d, g, false)): [h == g] void = let
    prval PixelsLent() = lent
    prval () = lent := PixelsLent()
in
end

implement frame_lend(r) = let
    val () = paint_rest(r)
    val+ @REND(canvas, _, _, _, _, _, _, _) = r
    val+ @CANVAS(pf, here, _ | p, _, w, h) = canvas
    prval (lent, pixels) = pixels_lent(here)
    prval () = here := lent
    prval () = mul_pos_pos_pos(pf)
    prval size = pf
    val frame = @{pixels = p, w = w, h = h}
    prval () = fold@(canvas)
    prval () = fold@(r)
in
    (size, pixels | frame)
end

implement frame_return(pixels | r) = let
    val+ @REND(canvas, _, _, _, _, _, _, _) = r
    val+ @CANVAS(size, here, _ | _, _, _, _) = canvas
    prval PixelsLent() = here
    prval () = here := PixelsHere(pixels)
    prval () = fold@(canvas)
    prval () = fold@(r)
in
end

implement frame_row{w,h,n}{y}(pf | y, w) = let
    prval row = mul_make{y,w}()
    prval () = mul_nat_nat_nat(row)
    prval after = mul_make{h - y,w}()
    prval () = mul_nat_nat_nat(after)
    prval () = mul_isfun(mul_distribute2(row, after), pf)
    prval () = mul_elim(row)
in
    (row | arith_mul(y, w))
end

implement frame_age_none() = 0ull

implement frame_age(r) = let
    val+ REND(_, _, _, _, _, _, _, s) = r
in
    s.age
end

implement frame_presented_age(r) = let
    val+ REND(_, _, _, _, _, _, _, s) = r
in
    s.presented
end

fn presented_at{l:addr}{d,g:int}{here:bool}(
    r: !RendBox(l, d, g, here),
    age: FrameAge
):<!wrt> void = let
    val+ @REND(_, _, _, _, _, _, _, s) = r
    val () = s.presented := age
in
    fold@(r)
end

implement frame_presented(r) = presented_at(r, frame_age(r))

implement frame_lost(r) = presented_at(r, frame_age_none())

implement frame_changed(r, y, after) = let
    val+ REND(CANVAS(_, lent, _ | _, _, _, _), bands, _, _, _, _, _, _) = r
    prval () = rows_lent(lent)
in
    bands_changed(bands, y, after)
end
