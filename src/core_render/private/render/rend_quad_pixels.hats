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
        val cr = gl_rf(c)
        val cg = gl_gf(c)
        val cb = gl_bf(c)
        val ca = gl_af(c)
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

fun blur_texture_params(): void = let
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
in
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)
end

fun blur_texture_prepare(r: !Rend): void =
    case+ r of
    | @REND(s) => let
            var tex: uint = s.blur_tex
            val fresh = tex = u0()
            val resized = s.blur_w <> s.vw orelse s.blur_h <> s.vh
            val () = if fresh then glGenTextures(1, tex) else ()
            val () = glBindTexture(GL_TEXTURE_2D, tex)
            val () =
                if fresh orelse resized then
                    glTexImage2D(
                        GL_TEXTURE_2D,
                        0,
                        GL_RGBA8,
                        s.vw,
                        s.vh,
                        0,
                        GL_RGBA,
                        GL_UNSIGNED_BYTE,
                        the_null_ptr
                    )
                else
                    ()
            val () = blur_texture_params()
            val () = s.blur_tex := tex
            val () = s.blur_w := s.vw
            val () = s.blur_h := s.vh
        in
            fold@(r)
        end

fun blur_capture_pixels(r: !Rend): void =
    case+ r of
    | @REND(s) => let
            val () = glBindTexture(GL_TEXTURE_2D, s.blur_tex)
            val () = glCopyTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 0, 0, s.vw, s.vh)
        in
            fold@(r)
        end

implement rend_capture(r) = let
    val () = rend_flush(r)
    val () = blur_texture_prepare(r)
in
    blur_capture_pixels(r)
end

typedef BlurSource = @{
    tex = uint,
    w = PxPos,
    h = PxPos
}

fun blur_source(r: !Rend): BlurSource =
    case+ r of
    | @REND(s) => let
            val source = @{tex = s.blur_tex, w = s.vw, h = s.vh}
        in
            fold@(r);
            source
        end

fun blur_upload(r: !Rend): void =
    case+ r of
    | @REND(s) => let
            val () = gl_airlock_upload_batch(s.vao, s.vbo, s.batch, s.nvert)
        in
            fold@(r)
        end

fun blur_draw(r: !Rend, radius: PxPos): void =
    case+ r of
    | @REND(s) => let
            val () = glUseProgram(s.blur_prog)
            val () = glUniform2f(s.blur_loc_view, i2f(s.vw), i2f(s.vh))
            val () = glUniform1i(s.blur_loc_tex, 0)
            val () = glUniform2f(s.blur_loc_pixel, i2f(radius) / i2f(s.vw), i2f(radius) / i2f(s.vh))
            val () = glActiveTexture(GL_TEXTURE0)
            val () = glBindTexture(GL_TEXTURE_2D, s.blur_tex)
            val () = glDrawArrays(GL_TRIANGLES, 0, s.nvert)
        in
            fold@(r)
        end

fun blur_restore(r: !Rend): void =
    case+ r of
    | @REND(s) => let
            val () = s.nvert := 0
            val () = s.reach := reach_none()
            val () = s.hold := BatchLoose()
            val () = s.mode := ShadeNone
            val () = s.tex := u0()
            val () = glUseProgram(s.prog)
            val () = glUniform2f(s.loc_view, i2f(s.vw), i2f(s.vh))
            val () = glUniform1i(s.loc_tex, 0)
        in
            fold@(r)
        end

fun ratio(n: double, d: PxPos): double = n / n_i2d(d)

implement rend_blur_rect(r, x, y, w, h, radius) =
    if w <= 0 orelse h <= 0 then
        ()
    else let
        val source = blur_source(r)
        (* blur_draw draws the whole batch with the blur program: it holds the blur quad alone, or
           nothing when the quad is outside the clip *)
        val () = rend_flush(r)
        val vtop = ratio(n_i2d(source.h) - n_i2d(y), source.h)
        val vbottom = ratio(n_i2d(source.h) - (n_i2d(y) + n_i2d(h)), source.h)
        val () = rend_quad_pixels(
            r,
            source.tex,
            ShadeRgba,
            n_i2d(x),
            n_i2d(y),
            n_i2d(w),
            n_i2d(h),
            ratio(n_i2d(x), source.w),
            vtop,
            ratio(n_i2d(x) + n_i2d(w), source.w),
            vbottom,
            col_white()
        )
        val () = blur_upload(r)
        val () = blur_draw(r, radius)
    in
        blur_restore(r)
    end

fun rect_draw(
    r: !Rend,
    w: WindowY,
    h: WindowY,
    rtl: WindowH,
    rtr: WindowH,
    rbr: WindowH,
    rbl: WindowH,
    bth: WindowH,
    bcol: uint,
    softness: WindowH
): void =
    case+ r of
    | @REND(s) => let
            val () = glUseProgram(s.rect_prog)
            val () = glUniform2f(s.rect_loc_view, i2f(s.vw), i2f(s.vh))
            val () = glUniform2f(s.rect_loc_size, i2f(w), i2f(h))
            val () = glUniform4f(s.rect_loc_radii, i2f(rtl), i2f(rtr), i2f(rbr), i2f(rbl))
            val () =
                glUniform4f(s.rect_loc_border, gl_rf(bcol), gl_gf(bcol), gl_bf(bcol), gl_af(bcol))
            val () = glUniform4f(s.rect_loc_params, i2f(bth), i2f(softness), i2f(0), i2f(0))
            val () = glDrawArrays(GL_TRIANGLES, 0, s.nvert)
        in
            fold@(r)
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
                gl_rf(c_top),
                gl_gf(c_top),
                gl_bf(c_top),
                gl_af(c_top),
                gl_rf(c_bot),
                gl_gf(c_bot),
                gl_bf(c_bot),
                gl_af(c_bot),
                near,
                near,
                f_sum(w, pad),
                f_sum(h, pad)
            )
            val () = blur_upload(r)
            val () = rect_draw(r, w, h, rtl, rtr, rbr, rbl, bth, bcol, softness)
        in
            blur_restore(r)
        end
    end

implement rend_rrect(r, x, y, w, h, rad, c) =
    rend_rrect_ex(r, x, y, w, h, rad, rad, rad, rad, c, c, 0, col_clear(), 1)

fun tex_params(): void = let
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)
in
end

implement rend_tex_r8(r, tex0, w, h) = let
    var tex: uint = tex0
    val () = if tex0 = u0() then glGenTextures(1, tex) else ()
    val () = glBindTexture(GL_TEXTURE_2D, tex)
    val () = glTexImage2D(GL_TEXTURE_2D, 0, GL_R8, w, h, 0, GL_RED, GL_UNSIGNED_BYTE, the_null_ptr)
    val () = tex_params()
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
implement rend_tex_sub_r8(r, tex, x, y, w, h, pixels) = let
    val () = glBindTexture(GL_TEXTURE_2D, tex)
    val () = glTexSubImage2D(GL_TEXTURE_2D, 0, x, y, w, h, GL_RED, GL_UNSIGNED_BYTE, pixels)
in
end

(* The GL upload starts at byte off of the indexed owner (off < n is proven by the caller's type).
   The pointer is only handed to GL, never read. *)
implement rend_tex_sub_bufn(r, tex, x, y, w, h, pixels, row, off) = let
    val () = glPixelStorei(GL_UNPACK_ROW_LENGTH, row)
    val () = rend_tex_sub_r8(r, tex, x, y, w, h, ptr_add<byte>(bufn_ptr(pixels), off))
in
    glPixelStorei(GL_UNPACK_ROW_LENGTH, 0)
end

implement rend_tex_rgba(r, w, h, pixels) = let
    var tex: uint = u0()
    val () = rend_flush(r)
    val () = glGenTextures(1, tex)
    val () = glBindTexture(GL_TEXTURE_2D, tex)
    val () = glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels)
    val () = tex_params()
in
    tex
end

implement rend_tex_free(tex) = let
    var t: uint = tex
    val () = if tex <> u0() then glDeleteTextures(1, t) else ()
in
end
