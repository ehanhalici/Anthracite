(* A renderer made, freed, and at the start of a frame. *)

implement tex_none() = TEX_NONE

implement tex_is_none(t) = t = TEX_NONE

fn words_at_start{w,h:pos | w <= PX_MAX; h <= PX_MAX}(w: int(w), h: int(h)):<> RendWords =
    @{
        clip = viewport_box(w, h),
        room = @{x0 = 0, y0 = 0, x1 = w, y1 = h},
        window_h = h,
        waiting = WaitingFree(),
        capture = CaptureNone(),
        captured = 0ull,
        stamp = TEX_NONE,
        age = 0ull,
        presented = 0ull
    }

implement render_over() = let
    val (pixels, gc | p) = pixels_make(1)
    val canvas = CANVAS(mul_make{1,1}(), PixelsHere(pixels), gc | p, 1, 1, 1)
in
    REND(
        canvas,
        bands_make(),
        listed_make<Piece>(),
        0,
        listed_make<RoundShape>(),
        SHELF_END(),
        copy_make(),
        words_at_start(1, 1)
    )
end

implement rend_close(r) = let
    val+ ~REND(canvas, bands, pieces, _, shapes, shelf, copy, _) = r
    val () = canvas_free(canvas)
    val () = bands_free(bands)
    val () = listed_free<Piece>(pieces)
    val () = listed_free<RoundShape>(shapes)
    val () = shelf_free(shelf)
in
    copy_free(copy)
end

(* The frame has w pixels a row and as many rows of the window's h as fit; its pixels are unknown. *)
fn frame_resize{w,h:pos | w <= PX_MAX; h <= PX_MAX}(r: !Rend, w: int(w), h: int(h)):<1> void = let
    val (pf | rows, n) = rows_that_fit(w, h)
    val () =
        if rows < h then
            println!(
                "event=frame_size status=rejected width=",
                w,
                " height=",
                h,
                " limit_pixels=",
                PIXELS_MAX_VALUE,
                " fallback=rows_that_fit rows=",
                rows
            )
        else
            ()
    val+ @REND(canvas, bands, _, _, _, _, _, _) = r
    val () = bands := bands_resize(bands, rows)
    val+ ~CANVAS(_, here, gc | p, c, _, _) = canvas
    prval PixelsHere(pixels) = here
in
    if n <= c then let
        val () = canvas := CANVAS(pf, PixelsHere(pixels), gc | p, c, w, rows)
    in
        fold@(r)
    end else let
        val () = mem_array_ptr_free<Pixel>(pixels, gc | p, i2sz(c))
        val (pixels, gc | p) = pixels_make(n)
        val () = canvas := CANVAS(pf, PixelsHere(pixels), gc | p, n, w, rows)
    in
        fold@(r)
    end
end

fn frame_is_sized(r: !Rend, w: PxPos, h: PxPos):<> bool = let
    val+ REND(CANVAS(_, _, _ | _, _, had, _), _, _, _, _, _, _, s) = r
in
    had = w andalso s.window_h = h
end

(* What a frame begins with: the ground all over. *)
fn ground_piece{w,h:pos | w <= PX_MAX; h <= PX_MAX}(w: int(w), h: int(h)):<> Piece =
    piece_fill(@{x0 = 0, y0 = 0, x1 = w, y1 = h}, pixel_of_color(col_bg()))

implement rend_fit(r, fit) = ()

implement rend_begin(r, w, h) = let
    val () =
        if frame_is_sized(r, w, h) then
            ()
        else
            frame_resize(r, w, h)
    val+ @REND(CANVAS(_, _, _ | _, _, across, rows), bands, pieces, painted, shapes, _, _, s) = r
    val ground = ground_piece(across, rows)
    val () = bands_begin(bands)
    val () = bands_touch(bands, 0, rows, piece_digest(ground, 0ull))
    val () = listed_empty<Piece>(pieces)
    val () = listed_add<Piece>(pieces, ground)
    val () = listed_empty<RoundShape>(shapes)
    val () = painted := 0
    val () = s.clip := viewport_box(w, h)
    val () = s.room := @{x0 = 0, y0 = 0, x1 = across, y1 = rows}
    val () = s.window_h := h
    val () = s.waiting := WaitingFree()
    val () = s.capture := CaptureNone()
in
    fold@(r)
end

implement rend_width(r) = let
    val+ REND(CANVAS(_, _, _ | _, _, across, _), _, _, _, _, _, _, _) = r
in
    across
end
