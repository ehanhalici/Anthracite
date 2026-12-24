(* The drawing calls of gfx/gfx.sats, written down as pieces. Nothing that paints no pixel is: a clear
   colour, or a box the clip leaves nothing of. *)

(* The piece goes to the list and its digest to the bands it reaches; source is what it paints with and
   does not hold itself (piece_digest). *)
fn piece_add(r: !Rend, p: Piece, source: ullint):<1> void = let
    val+ @REND(_, bands, pieces, _, _, _, _, _) = r
    val () = bands_touch(bands, p.box.y0, p.box.y1, piece_digest(p, source))
    val () = listed_add<Piece>(pieces, p)
in
    fold@(r)
end

(* The clip in force as pixels. *)
fn room(r: !Rend):<> PixelBox = let
    val+ REND(_, _, _, _, _, _, _, s) = r
in
    s.room
end

fn is_clear(color: Pixel):<> bool = color < 0x1000000u

(* What a rectangle covers inside a room; its edges may come in either order. *)
fn box_of_lines
    {x,y,w,h:int |
        ~DOC_PX_MAX <= x;
        x <= DOC_PX_MAX;
        ~DOC_PX_MAX <= y;
        y <= DOC_PX_MAX;
        ~DOC_PX_MAX <= w;
        w <= DOC_PX_MAX;
        ~DOC_PX_MAX <= h;
        h <= DOC_PX_MAX
    }
(room: PixelBox, x: llint(x), y: llint(y), w: llint(w), h: llint(h)):<> PixelBox = let
    val across = span_of_lines(x, llint_add(x, w), room.x0, room.x1)
    val down = span_of_lines(y, llint_add(y, h), room.y0, room.y1)
in
    @{x0 = across.first, y0 = down.first, x1 = across.last, y1 = down.last}
end

(* ---- Rectangles ---- *)

fn fill_add(r: !Rend, box: PixelBox, color: Pixel):<1> void =
    if is_clear(color) orelse box_is_empty(box) then
        ()
    else
        piece_add(r, piece_fill(box, color), 0ull)

implement rend_rect(r, x, y, w, h, c) = let
    val () = performance_note(PERF_GL_QUADS, 1)
    val box =
        box_of_lines(room(r), llint_of_int(x), llint_of_int(y), llint_of_int(w), llint_of_int(h))
in
    fill_add(r, box, pixel_of_color(c))
end

(* A piece that runs down from one colour to another between two rows, as a texture of one texel does. *)
fn gradient_add(
    r: !Rend,
    box: PixelBox,
    y0: double,
    y1: double,
    top: Pixel,
    bottom: Pixel
):<1> void = let
    val a = box.y0
    val b = box.y1
in
    if box_is_empty(box) then
        ()
    else if a < b then let
        var p: Piece = piece_fill(box, top)
        val () = p.kind := PieceGradient()
        val () = p.down := walk_between(y0, y1, 0.0, 1.0, 1, a, b)
        val () = p.lower := bottom
    in
        piece_add(r, p, 0ull)
    end else
        ()
end

implement rend_rect_grad(r, x, y, w, h, c_top, c_bot) =
    if c_top = c_bot then
        rend_rect(r, x, y, w, h, c_top)
    else let
        val () = performance_note(PERF_GL_QUADS, 1)
        val box = box_of_lines(
            room(r),
            llint_of_int(x),
            llint_of_int(y),
            llint_of_int(w),
            llint_of_int(h)
        )
        val top = pixel_of_color(c_top)
        val bottom = pixel_of_color(c_bot)
    in
        gradient_add(r, box, n_i2d(y), n_i2d(y) + n_i2d(h), top, bottom)
    end

(* ---- Textures ---- *)

fn wide(v: float):<> double = g0float2float_float_double(v)

(* A picture or a glyph over the box, whose edges are those of the whole quad. *)
fn texture_add(
    r: !Rend,
    kind: PieceKind,
    box: PixelBox,
    tex: Tex,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    u0: double,
    v0: double,
    u1: double,
    v1: double,
    color: Pixel
):<1> void = let
    val+ @REND(_, _, _, _, _, shelf, _, _) = r
    val known = shelf_raise(shelf, tex)
    val face = shelf_front(shelf)
    val () = fold@(r)
    val a = box.x0
    val b = box.x1
    val c = box.y0
    val d = box.y1
in
    if ~known then
        ()
    else if a < b then
        if c < d then let
            var p: Piece = piece_fill(box, color)
            val () = p.kind := kind
            val () = p.texture := tex
            val () = p.across := walk_between(wide(x0), wide(x1), u0, u1, face.w, a, b)
            val () = p.down := walk_between(wide(y0), wide(y1), v0, v1, face.h, c, d)
        in
            piece_add(r, p, face.stamp)
        end else
            ()
    else
        ()
end

(* No texture is what OpenGL samples as opaque black: no coverage at all, and a black picture. *)
implement rend_quad_pixels(r, tex, mode, x, y, w, h, u0, v0, u1, v1, c) = let
    val () = performance_note(PERF_GL_QUADS, 1)
    val x0 = anth_d2f(x)
    val y0 = anth_d2f(y)
    val x1 = anth_d2f(x + w)
    val y1 = anth_d2f(y + h)
    val room = room(r)
    val across = columns_of_edges(x0, x1, room.x0, room.x1)
    val down = rows_of_edges(y0, y1, room.y0, room.y1)
    val box = @{x0 = across.first, y0 = down.first, x1 = across.last, y1 = down.last}: PixelBox
    val color = pixel_of_color(c)
in
    if is_clear(color) orelse box_is_empty(box) then
        ()
    else
        case+ mode of
        | ShadeNone() => fill_add(r, box, color)
        | ShadeSolid() => fill_add(r, box, color)
        | ShadeAlpha() =>
            texture_add(r, PieceCover(), box, tex, x0, y0, x1, y1, u0, v0, u1, v1, color)
        | ShadeRgba() =>
            if tex_is_none(tex) then
                fill_add(r, box, color land PIXEL_SEAL)
            else
                texture_add(r, PiecePicture(), box, tex, x0, y0, x1, y1, u0, v0, u1, v1, color)
end

implement rend_quad(r, tex, mode, x, y, w, h, u0, v0, u1, v1, c) =
    rend_quad_pixels(r, tex, mode, n_i2d(x), n_i2d(y), n_i2d(w), n_i2d(h), u0, v0, u1, v1, c)

(* ---- Round rectangles ---- *)

fn round_add(r: !Rend, box: PixelBox, shape: RoundShape):<1> void = let
    val+ @REND(_, _, _, _, shapes, _, _, _) = r
    val place = listed_count(shapes)
    val () = listed_add<RoundShape>(shapes, shape)
    val () = fold@(r)
    var p: Piece = piece_fill(box, shape.top)
    val () = p.kind := PieceRound()
    val () = p.place := place
in
    piece_add(r, p, shape_digest(shape))
end

implement rend_rrect_ex(r, x, y, w, h, rtl, rtr, rbr, rbl, c_top, c_bot, bth, bcol, softness) =
    if w <= 0 orelse h <= 0 then
        ()
    else let
        val () = performance_note(PERF_GL_QUADS, 1)
        val shape = @{
            x = x,
            y = y,
            w = w,
            h = h,
            top_left = rtl,
            top_right = rtr,
            bottom_right = rbr,
            bottom_left = rbl,
            top = pixel_of_color(c_top),
            bottom = pixel_of_color(c_bot),
            border = bth,
            border_color = pixel_of_color(bcol),
            softness = softness
        }: RoundShape
        val rim = llint_of_int(round_rim(softness))
        val box = box_of_lines(
            room(r),
            llint_sub(llint_of_int(x), rim),
            llint_sub(llint_of_int(y), rim),
            llint_add(llint_of_int(w), llint_add(rim, rim)),
            llint_add(llint_of_int(h), llint_add(rim, rim))
        )
        val painted = is_clear(shape.top) andalso is_clear(shape.bottom)
        val bordered = bth > 0 andalso ~is_clear(shape.border_color)
    in
        if box_is_empty(box) orelse (painted andalso ~bordered) then
            ()
        else
            round_add(r, box, shape)
    end

implement rend_rrect(r, x, y, w, h, rad, c) =
    rend_rrect_ex(r, x, y, w, h, rad, rad, rad, rad, c, c, 0, col_clear(), 1)

(* ---- Clips ---- *)

fn clip_enter(r: !Rend, clip: RenderClipBox):<!wrt> void = let
    val+ @REND(CANVAS(_, _, _ | _, _, w, h), _, _, _, _, _, _, s) = r
    val () = s.clip := clip
    val () = s.room := box_of_clip(clip, w, h)
in
    fold@(r)
end

implement rend_clip_push(r, x, y, width, height) = let
    val+ REND(_, _, _, _, _, _, _, s) = r
    val parent = s.clip
    val () = clip_enter(
        r,
        render_clip_intersection(parent, @{x = x, y = y, width = width, height = height})
    )
in
    (ClipOpened() | parent)
end

implement rend_clip_pop(pf | r, parent) = let
    prval ClipOpened() = pf
in
    clip_enter(r, parent)
end

(* ---- Blurs ---- *)

(* What the frame shows by now is known by the digest of its bands, so a blur of a frame that is as
   before is as before too. *)
implement rend_capture(r) = let
    val+ @REND(_, bands, pieces, _, _, _, _, s) = r
    var p: Piece = piece_fill(@{x0 = 0, y0 = 0, x1 = 0, y1 = 0}, 0u)
    val () = p.kind := PieceCapture()
    val () = s.capture := CaptureTaken()
    val () = s.captured := bands_digest(bands)
    val () = listed_add<Piece>(pieces, p)
in
    fold@(r)
end

fn blur_add(r: !Rend, box: PixelBox, radius: PxPos, captured: Digest):<1> void = let
    var p: Piece = piece_fill(box, PIXEL_WHITE)
    val () = p.kind := PieceBlur()
    val () = p.place := radius
in
    if box_is_empty(box) then
        ()
    else
        piece_add(r, p, captured)
end

(* A frame without a capture has nothing to blur. *)
implement rend_blur_rect(r, x, y, w, h, radius) =
    if w <= 0 orelse h <= 0 then
        ()
    else let
        val () = performance_note(PERF_GL_QUADS, 1)
        val+ REND(_, _, _, _, _, _, _, s) = r
        val box = box_of_lines(
            room(r),
            llint_of_int(x),
            llint_of_int(y),
            llint_of_int(w),
            llint_of_int(h)
        )
    in
        case+ s.capture of
        | CaptureNone() => ()
        | CaptureTaken() => blur_add(r, box, radius, s.captured)
    end

(* ---- What the textures hold ---- *)

(* A stamp no texture had. *)
fn stamp_next(r: !Rend):<!wrt> TexStamp = let
    val+ @REND(_, _, _, _, _, _, _, s) = r
    val stamp = s.stamp + 1ull
    val () = s.stamp := stamp
    val () = fold@(r)
in
    stamp
end

implement rend_tex_r8(r, w, h) = let
    val name = stamp_next(r)
    val+ @REND(_, _, _, _, _, shelf, _, _) = r
    val made = shelf_add_cover(shelf, name, w, h)
    val () = fold@(r)
in
    if made then
        name
    else let
        val () = println!("event=texture_size status=rejected width=", w, " height=", h)
    in
        tex_none()
    end
end

implement rend_tex_rgba(pf | r, w, h, pixels) = let
    val name = stamp_next(r)
    val+ @REND(_, _, _, _, _, shelf, _, _) = r
    val () = shelf_add_picture(pf | shelf, name, w, h, pixels)
    val () = fold@(r)
in
    name
end

implement rend_tex_sub_r8(pf | r, tex, x, y, w, h, pixels, row, off) = let
    val () = paint_if_due(r, tex)
    val stamp = stamp_next(r)
    val+ @REND(_, _, _, _, _, shelf, _, _) = r
    val () = shelf_write_cover(pf | shelf, tex, stamp, x, y, w, h, pixels, row, off)
in
    fold@(r)
end

implement rend_tex_free(r, tex) =
    if tex_is_none(tex) then
        ()
    else let
        val () = paint_if_read(r, tex)
        val+ @REND(_, _, _, _, _, shelf, _, _) = r
        val () = shelf_drop(shelf, tex)
    in
        fold@(r)
    end
