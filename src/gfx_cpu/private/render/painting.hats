(* The pieces become pixels.

   Usually when the surface asks for the frame: then only the bands that changed are painted, from the
   ground up. Two things need more:
   - A blur reads the frame as it was at the capture, which the finished pixels no longer show. When any
     band of a frame with a capture changed, all of it is painted, in order. A frame with one capture,
     as every frame of the program is, is painted from the top down: what lies before the capture stays
     as many rows ahead of the rest as a blur reads, so the rows a blur still needs are few and near.
   - A texture that waiting pieces read may go, or its texels change after rend_flush (the font atlas
     starts over when it is full). Then what waits is painted first, all rows of it, and the rest of
     the frame goes on top later. The frame is painted in two parts then, and as no digest tells what
     the pixels in between were, every band counts as changed. *)

fn is_capture(k: PieceKind):<> bool =
    case+ k of
    | PieceFill() => false
    | PieceGradient() => false
    | PieceCover() => false
    | PiecePicture() => false
    | PieceRound() => false
    | PieceCapture() => true
    | PieceBlur() => false

(* The first capture among the pieces i .. k, or k. *)
fun next_capture{k:nat | k <= SZ_MAX}{i:nat | i <= k} .<k-i>. (
    pieces: !Pieces(k),
    k: int(k),
    i: int(i)
):<> [j:int | i <= j; j <= k] int(j) =
    if i < k then let
        val p = listed_at<Piece>(pieces, i)
    in
        if is_capture(p.kind) then
            i
        else
            next_capture(pieces, k, i + 1)
    end else
        k

fn box_join(a: PixelBox, b: PixelBox):<> PixelBox =
    if box_is_empty(a) then
        b
    else if box_is_empty(b) then
        a
    else
        @{x0 = min(a.x0, b.x0), y0 = min(a.y0, b.y0), x1 = max(a.x1, b.x1), y1 = max(a.y1, b.y1)}

(* What the blurs among the pieces i .. j read of the frame. *)
fun blurs_reach{k:nat | k <= SZ_MAX}{j:nat | j <= k}{i:nat | i <= j} .<j-i>. (
    pieces: !Pieces(k),
    w: PxPos,
    h: PxPos,
    i: int(i),
    j: int(j),
    known: PixelBox
):<> PixelBox =
    if i < j then let
        val p = listed_at<Piece>(pieces, i)
        val known = (
            case+ p.kind of
            | PieceFill() => known
            | PieceGradient() => known
            | PieceCover() => known
            | PiecePicture() => known
            | PieceRound() => known
            | PieceCapture() => known
            | PieceBlur() => box_join(known, blur_reach(p.box, piece_radius(p), w, h))
        ): PixelBox
    in
        blurs_reach(pieces, w, h, i + 1, j, known)
    end else
        known

(* The pieces from i on, over all rows; at a capture what its blurs read is copied, and what blurs still
   to be written down may read (later). *)
fun paint_in_order
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {k,m:nat | k <= SZ_MAX}
    {i:nat | i <= k}
    .<k-i>.
(
    pf: MUL(h, w, n) | frame: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    pieces: !Pieces(k),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: &Copy >> _,
    i: int(i),
    k: int(k),
    later: PixelBox
):<1> void = let
    val j = next_capture(pieces, k, i)
    val () = pieces_paint(pf | frame, w, 0, h, pieces, shapes, shelf, copy, i, j, PIXEL_OPEN)
in
    if j < k then let
        val reach = blurs_reach(pieces, w, h, j + 1, next_capture(pieces, k, j + 1), later)
        val () = copy_open(pf | copy, w, h, reach, h)
        val () = copy_take(pf | copy, frame, w, 0, h)
    in
        paint_in_order(pf | frame, w, h, pieces, shapes, shelf, copy, j + 1, k, later)
    end else
        ()
end

(* ---- A frame with one capture, from the top down ---- *)

(* The alpha of the rows y .. b (cpu_ink.sats PIXEL_SEAL). *)
fun rows_seal
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {b:nat | b <= h}
    {y:nat | y <= b}
    .<b-y>.
(pf: MUL(h, w, n) | frame: &(@[Pixel][c]), w: int(w), y: int(y), b: int(b)):<!wrt> void =
    if y < b then let
        val () = run_seal(frame, row_start(pf | y, w), w)
    in
        rows_seal(pf | frame, w, y + 1, b)
    end else
        ()

(* So many rows at a time are painted before the capture, and after it: they stay in the cache until
   they are finished. *)
#define ROWS_AHEAD 64
#define ROWS_BEHIND 32

(* The most rows a blur reads on either side of a row, of those among the pieces i .. k. *)
fun blurs_beside{k:nat | k <= SZ_MAX}{i:nat | i <= k} .<k-i>. (
    pieces: !Pieces(k),
    k: int(k),
    i: int(i),
    most: PxNat
):<> PxNat =
    if i < k then let
        val p = listed_at<Piece>(pieces, i)
        val beside = (
            case+ p.kind of
            | PieceFill() => 0
            | PieceGradient() => 0
            | PieceCover() => 0
            | PiecePicture() => 0
            | PieceRound() => 0
            | PieceCapture() => 0
            | PieceBlur() => min(rows_beside(piece_radius(p)), PX_MAX_VALUE)
        ): PxNat
    in
        blurs_beside(pieces, k, i + 1, max(most, beside))
    end else
        most

(* The rows a .. b with what lies before the capture j, and their part of the copy. *)
fun ahead_paint
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {k,m:nat}
    {j:nat | j <= k; j <= SZ_MAX}
    {b:nat | b <= h}
    {a:nat | a <= h}
    .<max(b-a,0)>.
(
    pf: MUL(h, w, n) | frame: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    pieces: !Pieces(k),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: !Copy,
    j: int(j),
    a: int(a),
    b: int(b)
):<!wrt> [r:nat | b <= r; a <= r; r <= h] int(r) =
    if a < b then let
        val e = a + min(ROWS_AHEAD, h - a)
        val () = pieces_paint(pf | frame, w, a, e, pieces, shapes, shelf, copy, 0, j, PIXEL_OPEN)
        val () = copy_take(pf | copy, frame, w, a, e)
    in
        ahead_paint(pf | frame, w, h, pieces, shapes, shelf, copy, j, e, b)
    end else
        a

(* The frame from row y on; what lies before the capture j is painted down to row a already. *)
fun paint_downwards
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {k,m:nat | k <= SZ_MAX}
    {j:nat | j < k}
    {a:nat | a <= h}
    {y:nat | y <= h}
    .<h-y>.
(
    pf: MUL(h, w, n) | frame: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    pieces: !Pieces(k),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: !Copy,
    j: int(j),
    k: int(k),
    beside: PxNat,
    a: int(a),
    y: int(y)
):<!wrt> void =
    if y < h then let
        val b = y + min(ROWS_BEHIND, h - y)
        val a = ahead_paint(pf | frame, w, h, pieces, shapes, shelf, copy, j, a, min(b + beside, h))
        val () =
            pieces_paint(pf | frame, w, y, b, pieces, shapes, shelf, copy, j + 1, k, PIXEL_OPEN)
        val () = rows_seal(pf | frame, w, y, b)
    in
        paint_downwards(pf | frame, w, h, pieces, shapes, shelf, copy, j, k, beside, a, b)
    end else
        ()

(* All of a frame whose only capture is the piece j. The rows a blur of a strip reads end beside rows
   after it, and the first of them is as far before it; what was painted ahead goes less than one step
   farther. *)
fn paint_around
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {k,m:nat | k <= SZ_MAX}
    {j:nat | j < k}
(
    pf: MUL(h, w, n) | frame: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    pieces: !Pieces(k),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: &Copy >> _,
    j: int(j),
    k: int(k)
):<1> void = let
    val nothing = @{x0 = 0, y0 = 0, x1 = 0, y1 = 0}: PixelBox
    val reach = blurs_reach(pieces, w, h, j + 1, k, nothing)
    val beside = blurs_beside(pieces, k, j + 1, 0)
    val room = min(ROWS_AHEAD + ROWS_BEHIND + 2 * beside, PX_MAX_VALUE)
    val () = copy_open(pf | copy, w, h, reach, room)
in
    paint_downwards(pf | frame, w, h, pieces, shapes, shelf, copy, j, k, beside, 0, 0)
end

(* All pieces on the rows that changed after an age, from row y on. *)
fun paint_changed
    {c:nat | c <= PIXELS_MAX}
    {w,h:pos; n:nat | w <= PX_MAX; h <= PX_MAX; n <= c}
    {k,m:nat}
    {y:nat | y <= h}
    .<h-y>.
(
    pf: MUL(h, w, n) | frame: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    bands: !Bands(h),
    pieces: !Pieces(k),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: !Copy,
    y: int(y),
    after: FrameAge
):<!wrt> void = let
    val run = bands_changed(bands, y, after)
    val a = run.first
    val b = run.last
in
    if a < b then let
        val k = listed_count(pieces)
        val () = pieces_paint(pf | frame, w, a, b, pieces, shapes, shelf, copy, 0, k, PIXEL_SEAL)
    in
        paint_changed(pf | frame, w, h, bands, pieces, shapes, shelf, copy, b, after)
    end else
        ()
end

(* What waits is painted now, over all rows, for the texels it reads are about to change. *)
fn paint_waiting(r: !Rend):<1> void = let
    val t0 = performance_mark()
    val () = performance_note(PERF_GL_FLUSH_CALLS, 1)
    val+ @REND(canvas, bands, pieces, painted, shapes, shelf, copy, s) = r
    val+ @CANVAS(pf, here, _ | p, _, w, h) = canvas
    prval PixelsHere(pixels) = here
    val k = listed_count(pieces)
    val whole = @{x0 = 0, y0 = 0, x1 = w, y1 = h}: PixelBox
    val () = paint_in_order(pf | !p, w, h, pieces, shapes, shelf, copy, painted, k, whole)
    val () = bands_forget(bands)
    val () = painted := k
    val () = s.waiting := WaitingFree()
    prval () = here := PixelsHere(pixels)
    prval () = fold@(canvas)
    prval () = fold@(r)
in
    performance_mark_end(PERF_PHASE_REND_FLUSH, t0)
end

(* Whether a piece of i .. k paints with a texture. *)
fun is_read{k:nat | k <= SZ_MAX}{i:nat | i <= k} .<k-i>. (
    pieces: !Pieces(k),
    k: int(k),
    i: int(i),
    tex: TexName
):<> bool =
    if i < k then let
        val p = listed_at<Piece>(pieces, i)
    in
        if p.texture = tex then
            true
        else
            is_read(pieces, k, i + 1, tex)
    end else
        false

(* Before a texture goes. *)
fn paint_if_read(r: !Rend, tex: TexName):<1> void = let
    val+ REND(_, _, pieces, painted, _, _, _, _) = r
in
    if is_read(pieces, listed_count(pieces), painted, tex) then
        paint_waiting(r)
    else
        ()
end

(* Before a texel of it changes: a caller that did not flush writes only what no waiting piece reads
   (gfx/gfx.sats). *)
fn paint_if_due(r: !Rend, tex: TexName):<1> void = let
    val+ REND(_, _, _, _, _, _, _, s) = r
in
    case+ s.waiting of
    | WaitingFree() => ()
    | WaitingFirst() => paint_if_read(r, tex)
end
