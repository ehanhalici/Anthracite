implement rend_quad_pixels(r, tex, mode, x, y, w, h, u0d, v0d, u1d, v1d, c) = let
    val () = performance_note(PERF_GL_QUADS, 1)
    val x0 = anth_d2f(x)
    val y0 = anth_d2f(y)
    val x1 = anth_d2f(x + w)
    val y1 = anth_d2f(y + h)
    val show = quad_admit(r, x0, y0, x1, y1)
in
    if quad_hidden(show) then
        ()
    else let
        val () = bind_mode(r, mode, tex)
        val cr = color_red(c)
        val cg = color_green(c)
        val cb = color_blue(c)
        val ca = color_alpha(c)
        val solid = is_shade(mode, ShadeSolid)
        val uu0 = (
            if solid then
                i2f(SOLID_VERTEX_U)
            else
                anth_d2f(u0d)
        ): float
        val vv0 = anth_d2f(v0d)
        val uu1 = (
            if solid then
                i2f(SOLID_VERTEX_U)
            else
                anth_d2f(u1d)
        ): float
        val vv1 = anth_d2f(v1d)
        val () = push_quad(r, x0, y0, x1, y1, cr, cg, cb, ca, cr, cg, cb, ca, uu0, vv0, uu1, vv1)
    in
        quad_queued(r, show)
    end
end

implement rend_quad(r, tex, mode, x, y, w, h, u0d, v0d, u1d, v1d, c) =
    rend_quad_pixels(r, tex, mode, n_i2d(x), n_i2d(y), n_i2d(w), n_i2d(h), u0d, v0d, u1d, v1d, c)

implement rend_capture(r) = let
    val () = rend_flush(r)
    val+ @REND(s) = r
    val () = gpu_capture(s.dev, s.vw, s.vh)
in
    fold@(r)
end

(* What a draw of its own leaves: an empty batch that samples nothing. *)
fn batch_reset(r: !Rend): void = let
    val () = batch_empty(r)
in
    batch_take(r, ShadeNone(), gpu_tex_none())
end

fun ratio(n: double, d: PxPos): double = n / n_i2d(d)

(* The captured frame's texture and the size of the frame. *)
typedef Captured = @{
    tex = Tex,
    w = PxPos,
    h = PxPos
}

fn captured(r: !Rend): Captured = let
    val+ @REND(s) = r
    val source = @{tex = gpu_captured(s.dev), w = s.vw, h = s.vh}
    val () = fold@(r)
in
    source
end

fn blurred_draw(r: !Rend, radius: PxPos): void = let
    val+ @REND(s) = r
    val () = gpu_draw_blurred(s.dev, s.vw, s.vh, s.batch, s.nvert, radius)
    val () = fold@(r)
in
    batch_reset(r)
end

implement rend_blur_rect(r, x, y, w, h, radius) =
    if w <= 0 orelse h <= 0 then
        ()
    else let
        val source = captured(r)
        (* the blurred draw takes the whole batch: it holds the blurred quad alone, or nothing when
           the quad is outside the clip *)
        val () = rend_flush(r)
        val () = rend_quad_pixels(
            r,
            source.tex,
            ShadeRgba,
            n_i2d(x),
            n_i2d(y),
            n_i2d(w),
            n_i2d(h),
            ratio(n_i2d(x), source.w),
            gpu_captured_v(n_i2d(y), source.h),
            ratio(n_i2d(x) + n_i2d(w), source.w),
            gpu_captured_v(n_i2d(y) + n_i2d(h), source.h),
            col_white()
        )
    in
        blurred_draw(r, radius)
    end

fn round_draw(r: !Rend, shape: RoundRect): void = let
    val+ @REND(s) = r
    val () = gpu_draw_round(s.dev, s.vw, s.vh, s.batch, s.nvert, shape)
    val () = fold@(r)
in
    batch_reset(r)
end

(* The rectangle is drawn by its own program, alone in the batch; the texture coordinates of its
   corners are their distances from its own origin. *)
implement rend_rrect_ex(r, x, y, w, h, rtl, rtr, rbr, rbl, c_top, c_bot, bth, bcol, softness) =
    if w <= 0 orelse h <= 0 then
        ()
    else let
        val () = performance_note(PERF_GL_QUADS, 1)
        val pad = if softness > 1 then softness else 0
        val x0 = f_diff(x, pad)
        val y0 = f_diff(y, pad)
        val x1 = f_sum3(x, w, pad)
        val y1 = f_sum3(y, h, pad)
    in
        if quad_hidden(quad_admit(r, x0, y0, x1, y1)) then
            ()
        else let
            val () = rend_flush(r)
            val near = f_diff(0, pad)
            val () = push_quad(
                r,
                x0,
                y0,
                x1,
                y1,
                color_red(c_top),
                color_green(c_top),
                color_blue(c_top),
                color_alpha(c_top),
                color_red(c_bot),
                color_green(c_bot),
                color_blue(c_bot),
                color_alpha(c_bot),
                near,
                near,
                f_sum(w, pad),
                f_sum(h, pad)
            )
        in
            round_draw(
                r,
                @{
                    w = w,
                    h = h,
                    top_left = rtl,
                    top_right = rtr,
                    bottom_right = rbr,
                    bottom_left = rbl,
                    border = bth,
                    border_color = bcol,
                    softness = softness
                }
            )
        end
    end

implement rend_rrect(r, x, y, w, h, rad, c) =
    rend_rrect_ex(r, x, y, w, h, rad, rad, rad, rad, c, c, 0, col_clear(), 1)

implement rend_tex_r8(r, w, h) = let
    val+ @REND(s) = r
    val tex = gpu_tex_r8(s.dev, w, h)
    val () = fold@(r)
    val () = rend_flush(r)
in
    tex
end

(* No flush: the quads still in the batch keep sampling what they sampled. The one caller, the
   font atlas (data_font/atlas/font_atlas.dats), writes a glyph only into a box no queued quad
   reads: a box packed after every box drawn since the last reset (to their right with a two-pixel
   margin, or in a new row two pixels below the tallest of them), and a quad reads its own box
   and, filtered linearly, at most one texel beyond it. The atlas reset that reuses boxes flushes
   first (reset_atlas), and a new texture is flushed for in rend_tex_r8. The batch is drawn later
   with the texture it names and the same order of quads, so every pixel is the same. *)
implement rend_tex_sub_r8(pf | r, tex, x, y, w, h, pixels, row, off) = let
    val+ @REND(s) = r
    val () = gpu_tex_sub_r8(pf | s.dev, tex, x, y, w, h, pixels, row, off)
in
    fold@(r)
end

implement rend_tex_rgba(pf | r, w, h, pixels) = let
    val () = rend_flush(r)
    val+ @REND(s) = r
    val tex = gpu_tex_rgba(pf | s.dev, w, h, pixels)
    val () = fold@(r)
in
    tex
end

implement rend_tex_free(r, tex) = let
    val+ @REND(s) = r
    val () = gpu_tex_free(s.dev, tex)
in
    fold@(r)
end
